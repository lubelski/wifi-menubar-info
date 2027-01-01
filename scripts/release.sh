#!/usr/bin/env bash
# Builds, signs, notarizes and publishes a release that installed copies update to.
#
#   scripts/release.sh 1.2.0            # publish version 1.2.0 from main
#   scripts/release.sh 1.2.0 --dry-run  # build the files into build/release, publish nothing
#   scripts/release.sh --check          # say whether this Mac can release now, change nothing
#   scripts/release.sh 1.2.0 --without-start-check  # publish at once, see below
#
# A release is a GitHub Release tagged v<version> with two files: the zipped app and
# appcast.xml, the feed Sparkle reads. Installed copies fetch the feed from the latest
# release, so making a release the latest is what ships the update.
#
# It is published as a prerelease first, which installed copies are not offered. The
# agents' workstation sees it, starts the app, lets the release before update itself to it,
# and writes the result as a commit status. Only when that passed does this script make it
# the latest release. When it failed, or no answer came, the script removes the prerelease
# and its tag again and exits with an error. A tag left behind would pass for a release.
# If the script is killed while it waits, remove both by hand.
#
# --without-start-check skips all that, for when the workstation is not there to answer.
#
# --check needs no version and no clean tree. It prints one line for each of the Developer
# ID identity, the notarization credentials (with a real notarytool history call), the
# Sparkle public key, and the gh login, and exits 0 only when all of them work.
#
# One-time setup on the Mac that releases:
#   1. A Developer ID Application certificate in the Keychain.
#   2. Notarization credentials, one of these two:
#      a. An App Store Connect API key. This is the way to release with the screen locked
#         or with no one at the Mac. Make a team key in App Store Connect, Users and Access,
#         Integrations, and put three lines in ~/.appstoreconnect/notary.conf (mode 600):
#           NOTARY_KEY_FILE=~/.appstoreconnect/private_keys/AuthKey_<key id>.p8
#           NOTARY_KEY_ID=<key id>
#           NOTARY_ISSUER_ID=<issuer id>
#         The file is read as KEY=VALUE lines, never run. Blank lines and # comments are
#         ignored, and any other key is an error.
#      b. A notarization login in the Keychain:  xcrun notarytool store-credentials AIMeter
#         It works for a person at the Mac. macOS does not open it while the screen is
#         locked. The login belongs to the Apple ID, not the app, so it is shared with the
#         other apps released from the same Mac.
#      The script uses the first that is set up: NOTARY_KEY_FILE, NOTARY_KEY_ID, and
#      NOTARY_ISSUER_ID in the environment, then the conf file, then the keychain profile.
#      A conf file that exists but is incomplete, or names a key file that is not there,
#      stops the release instead of falling back.
#   3. A Sparkle signing key: .build/artifacts/sparkle/Sparkle/bin/generate_keys
#      It keeps the private key in the Keychain and prints the public key. Put the public
#      key in scripts/sparkle-public-key.txt. Back the private key up: without it, installed
#      copies can't be updated. generate_keys reuses a key that is already in the Keychain,
#      so on a Mac that releases other apps this is the same key.
#
# Environment, all optional:
#   WIFI_MENUBAR_INFO_RELEASE_REPO      The GitHub repository that hosts releases. Defaults to
#                                       structuralists/wifi-menubar-info. Installed copies download the feed
#                                       and the zip without signing in, so it must be public.
#   NOTARY_KEY_FILE                     The API key's .p8 file, its key ID, and its issuer ID.
#   NOTARY_KEY_ID                       Used only when all three are set, ahead of the conf file.
#   NOTARY_ISSUER_ID
#   NOTARY_CONF                         The file with the API key lines. Defaults to
#                                       ~/.appstoreconnect/notary.conf.
#   WIFI_MENUBAR_INFO_NOTARY_PROFILE    The notarytool profile name, used when there is no API key.
#                                       Defaults to AIMeter.
#   WIFI_MENUBAR_INFO_SPARKLE_KEY_FILE  A file with the private signing key, instead of the Keychain.
#   WIFI_MENUBAR_INFO_PUBLIC_KEY        The public signing key, instead of scripts/sparkle-public-key.txt.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  echo "usage: scripts/release.sh <version> [--dry-run]   (for example 1.2.0)" >&2
  echo "       scripts/release.sh <version> --without-start-check" >&2
  echo "       scripts/release.sh --check" >&2
  exit 2
}

VERSION="${1:-}"
CHECK_ONLY=false
DRY_RUN=false
START_CHECK=true
if [[ "$VERSION" == "--check" ]]; then
  CHECK_ONLY=true
  [[ $# -eq 1 ]] || usage
else
  # Anything else is refused, so that a mistyped --dry-run never publishes.
  case "$#:${2:-}" in
    1:) ;;
    2:--dry-run) DRY_RUN=true ;;
    2:--without-start-check) START_CHECK=false ;;
    *) usage ;;
  esac
  [[ "$VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || usage
fi

REPO="${WIFI_MENUBAR_INFO_RELEASE_REPO:-structuralists/wifi-menubar-info}"
NOTARY_PROFILE="${WIFI_MENUBAR_INFO_NOTARY_PROFILE:-AIMeter}"
TAG="v$VERSION"
SPARKLE_BIN=.build/artifacts/sparkle/Sparkle/bin
OUT=build/release
ZIP="$OUT/wifi-menubar-info-$VERSION.zip"

fail() { echo "error: $*" >&2; exit 1; }

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

# --- Notarization credentials ---

NOTARY_CONF_DEFAULT="$HOME/.appstoreconnect/notary.conf"
NOTARY_CONF="${NOTARY_CONF:-$NOTARY_CONF_DEFAULT}"
NOTARY_ARGS=()
NOTARY_METHOD=""
NOTARY_USES_KEY=false
NOTARY_ERROR=""
# A blank line or a comment in the conf file.
NOTARY_SKIP_LINE='^[[:space:]]*(#.*)?$'

# Sets NOTARY_ARGS, the arguments every notarytool call gets, and NOTARY_METHOD, which
# names the method for the log. On a problem it sets NOTARY_ERROR and returns 1. Nothing
# it prints holds the key ID, the issuer ID, or the key file's path.
choose_notary_credentials() {
  local key_file="${NOTARY_KEY_FILE:-}" key_id="${NOTARY_KEY_ID:-}" issuer="${NOTARY_ISSUER_ID:-}"
  local from line name value missing=""
  # shellcheck disable=SC2088 # The tilde is text for messages, not a path to expand.
  local conf_name="~/.appstoreconnect/notary.conf"
  [[ "$NOTARY_CONF" == "$NOTARY_CONF_DEFAULT" ]] || conf_name="the file NOTARY_CONF names"

  if [[ -n "$key_file" && -n "$key_id" && -n "$issuer" ]]; then
    from="the environment"
  elif [[ -e "$NOTARY_CONF" ]]; then
    from="$conf_name"
    key_file="" key_id="" issuer=""
    if [[ ! -f "$NOTARY_CONF" || ! -r "$NOTARY_CONF" ]]; then
      NOTARY_ERROR="$conf_name is not a readable file"
      return 1
    fi
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      [[ "$line" =~ $NOTARY_SKIP_LINE ]] && continue
      if [[ "$line" != *=* ]]; then
        NOTARY_ERROR="$conf_name has a line that is not KEY=VALUE"
        return 1
      fi
      name="${line%%=*}"
      name="${name#"${name%%[![:space:]]*}"}"
      name="${name%"${name##*[![:space:]]}"}"
      value="${line#*=}"
      value="${value#"${value%%[![:space:]]*}"}"
      value="${value%"${value##*[![:space:]]}"}"
      case "$name" in
        NOTARY_KEY_FILE) key_file="$value" ;;
        NOTARY_KEY_ID) key_id="$value" ;;
        NOTARY_ISSUER_ID) issuer="$value" ;;
        *)
          NOTARY_ERROR="$conf_name sets $name. It may set only NOTARY_KEY_FILE, NOTARY_KEY_ID, and NOTARY_ISSUER_ID"
          return 1
          ;;
      esac
    done < "$NOTARY_CONF"
    [[ -n "$key_file" ]] || missing="$missing NOTARY_KEY_FILE"
    [[ -n "$key_id" ]] || missing="$missing NOTARY_KEY_ID"
    [[ -n "$issuer" ]] || missing="$missing NOTARY_ISSUER_ID"
    if [[ -n "$missing" ]]; then
      NOTARY_ERROR="$conf_name is incomplete. It does not set:$missing"
      return 1
    fi
  else
    NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE")
    NOTARY_METHOD="the keychain profile '$NOTARY_PROFILE'"
    NOTARY_USES_KEY=false
    return 0
  fi

  # shellcheck disable=SC2088 # A leading ~/ in the value is expanded here, by hand.
  if [[ "$key_file" == "~/"* ]]; then
    key_file="$HOME/${key_file#"~/"}"
  fi
  if [[ ! -f "$key_file" || ! -r "$key_file" ]]; then
    NOTARY_ERROR="NOTARY_KEY_FILE, from $from, names a key file that is missing or not a readable file"
    return 1
  fi
  NOTARY_ARGS=(--key "$key_file" --key-id "$key_id" --issuer "$issuer")
  NOTARY_METHOD="the App Store Connect API key from $from"
  NOTARY_USES_KEY=true
}

# A read-only call that proves the credentials work.
notary_works() { xcrun notarytool history "${NOTARY_ARGS[@]}" >/dev/null 2>&1; }

# --- Checks, before anything is built ---

PUBLIC_KEY="${WIFI_MENUBAR_INFO_PUBLIC_KEY:-$(cat scripts/sparkle-public-key.txt 2>/dev/null || true)}"

if $CHECK_ONLY; then
  ready=true

  printf '%-28s ' "Developer ID identity:"
  identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  if [[ "$identities" == *"Developer ID Application"* ]]; then
    echo "ok"
  else
    echo "MISSING - see step 1 at the top of this script"; ready=false
  fi

  printf '%-28s ' "Notarization credentials:"
  if ! choose_notary_credentials; then
    echo "FAILED - $NOTARY_ERROR"; ready=false
  elif notary_works; then
    echo "ok, with $NOTARY_METHOD"
  else
    echo "FAILED - notarytool history did not work with $NOTARY_METHOD. See step 2 at the top of this script"; ready=false
  fi

  printf '%-28s ' "Sparkle public key:"
  if [[ -n "$PUBLIC_KEY" ]]; then
    echo "ok"
  else
    echo "MISSING - see step 3 at the top of this script"; ready=false
  fi

  printf '%-28s ' "gh auth:"
  if gh auth status >/dev/null 2>&1; then
    echo "ok"
  else
    echo "MISSING - run: gh auth login"; ready=false
  fi

  if $ready; then
    echo "Ready to release."
    exit 0
  fi
  echo "Not ready."
  exit 1
fi

[[ -n "$PUBLIC_KEY" ]] || fail "no Sparkle public key. See step 3 at the top of this script."

if ! $DRY_RUN; then
  [[ -z "$(git status --porcelain)" ]] || fail "the working tree has uncommitted changes"
  git fetch --quiet origin main --tags
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] \
    || fail "HEAD is not origin/main. Releases are built from main, so build numbers only grow."
  git rev-parse --quiet --verify "refs/tags/$TAG" >/dev/null && fail "tag $TAG already exists"
  security find-identity -v -p codesigning | grep -q "Developer ID Application" \
    || fail "no Developer ID Application certificate in the Keychain"
  choose_notary_credentials || fail "$NOTARY_ERROR"
  echo "Notarizing with $NOTARY_METHOD"
  if ! notary_works; then
    if $NOTARY_USES_KEY; then
      fail "notarytool history did not work with $NOTARY_METHOD. See step 2 at the top of this script."
    fi
    fail "no notarytool profile named '$NOTARY_PROFILE'. Run: xcrun notarytool store-credentials $NOTARY_PROFILE"
  fi
fi

# --- Build ---

WIFI_MENUBAR_INFO_VERSION="$VERSION" \
WIFI_MENUBAR_INFO_FEED_URL="https://github.com/$REPO/releases/latest/download/appcast.xml" \
WIFI_MENUBAR_INFO_PUBLIC_KEY="$PUBLIC_KEY" \
  ./scripts/bundle.sh

APP="build/wifi-menubar-info.app"
rm -rf "$OUT"
mkdir -p "$OUT"

# --- Notarize ---

if $DRY_RUN; then
  echo "Dry run: skipping notarization"
else
  # Apple notarizes an archive, but the ticket is stapled to the app. So zip, submit,
  # staple, and zip again below with the ticket inside.
  ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
  xcrun notarytool submit "$OUT/notarize.zip" "${NOTARY_ARGS[@]}" --wait
  rm "$OUT/notarize.zip"
  xcrun stapler staple "$APP"
  spctl --assess --type execute "$APP"
fi

# --- Feed ---

ditto -c -k --keepParent "$APP" "$ZIP"
KEY_ARGS=()
[[ -n "${WIFI_MENUBAR_INFO_SPARKLE_KEY_FILE:-}" ]] && KEY_ARGS=(--ed-key-file "$WIFI_MENUBAR_INFO_SPARKLE_KEY_FILE")
"$SPARKLE_BIN/generate_appcast" ${KEY_ARGS[@]+"${KEY_ARGS[@]}"} \
  --download-url-prefix "https://github.com/$REPO/releases/download/$TAG/" \
  --link "https://github.com/$REPO" \
  -o "$OUT/appcast.xml" "$OUT"
grep -q 'sparkle:edSignature=' "$OUT/appcast.xml" || fail "the feed has no signature for the update"

if $DRY_RUN; then
  echo "Dry run: built $ZIP and $OUT/appcast.xml, published nothing"
  exit 0
fi

# --- Publish ---

TAG_MADE=false
TAG_PUSHED=false
SHIPPED=false

# What GitHub has for the tag now: shipped, unshipped (a prerelease or a draft), none, or
# unknown when it does not answer.
release_state() {
  local answer
  if answer="$(gh release view "$TAG" --repo "$REPO" --json isDraft,isPrerelease \
    -q 'if .isDraft or .isPrerelease then "unshipped" else "shipped" end' 2>&1)"; then
    echo "$answer"
  elif [[ "$answer" == *"release not found"* ]]; then
    echo none
  else
    echo unknown
  fi
}

# Runs however the script ends. Removes what this run published, unless it shipped.
remove_unshipped() {
  local code=$? left=""
  trap - EXIT
  if $SHIPPED || ! $TAG_MADE; then exit "$code"; fi
  [[ $code -ne 0 ]] || code=1
  if $TAG_PUSHED; then
    case "$(release_state)" in
      shipped)
        echo "error: $TAG is a full release, so it was left in place. Look at it: installed copies may have it." >&2
        exit "$code"
        ;;
      unknown)
        echo "error: GitHub does not say whether $TAG shipped, so nothing was removed. If it is still a prerelease, remove it and its tag by hand." >&2
        exit "$code"
        ;;
      unshipped) gh release delete "$TAG" --repo "$REPO" --yes || left="the prerelease $TAG" ;;
    esac
    git push --quiet origin ":refs/tags/$TAG" || left="${left:+$left and }the tag $TAG on GitHub"
  fi
  git tag -d "$TAG" >/dev/null || left="${left:+$left and }the local tag $TAG"
  if [[ -n "$left" ]]; then
    echo "error: $TAG did not ship, and could not be cleaned up. Remove by hand: $left" >&2
  else
    echo "$TAG did not ship. Its prerelease and tag are removed." >&2
  fi
  exit "$code"
}

# Waits for the workstation to start this very zip. Every status it writes names the zip's
# SHA-256, so an answer about another build is never taken for this one.
wait_for_start_check() {
  local commit digest answer state="" started=false waited=0
  commit="$(git rev-parse HEAD)"
  digest="$(shasum -a 256 "$ZIP" | cut -d ' ' -f 1)"
  echo "Waiting for the workstation to start $TAG"
  while (( waited < 600 )); do
    sleep 10
    waited=$((waited + 10))
    answer="$(gh api "repos/$REPO/commits/$commit/statuses?per_page=100" -q "
      [.[] | select(.context == \"starts-on-workstation\" and ((.description // \"\") | contains(\"$digest\")))]
      | first // empty | .state + \" \" + .description" 2>/dev/null || true)"
    state="${answer%% *}"
    case "$state" in
      success) echo "The workstation started it: ${answer#* }"; return 0 ;;
      failure | error) fail "the start check did not pass: ${answer#* }" ;;
      pending) started=true ;;
    esac
    if ! $started && (( waited >= 180 )); then
      fail "the workstation did not begin the start check within 3 minutes. Is it on?"
    fi
  done
  fail "the start check gave no result within 10 minutes"
}

trap remove_unshipped EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

git tag "$TAG"
TAG_MADE=true
git push origin "$TAG"
TAG_PUSHED=true
PRERELEASE_ARGS=()
$START_CHECK && PRERELEASE_ARGS=(--prerelease)
gh release create "$TAG" "$ZIP" "$OUT/appcast.xml" --repo "$REPO" --title "wifi-menubar-info $VERSION" \
  --generate-notes ${PRERELEASE_ARGS[@]+"${PRERELEASE_ARGS[@]}"}
if $START_CHECK; then
  wait_for_start_check
  # The answer can get lost after GitHub made the change, so ask what it is now.
  gh release edit "$TAG" --repo "$REPO" --prerelease=false --latest || [[ "$(release_state)" == shipped ]] \
    || fail "GitHub did not make $TAG the latest release"
fi
SHIPPED=true
echo "Released $TAG. Installed copies pick it up at their next update check."
