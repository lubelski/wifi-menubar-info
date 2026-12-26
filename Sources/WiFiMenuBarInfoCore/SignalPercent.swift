/// Turns a signal strength in dBm into a percentage: 0% at -100 dBm, 100% at -30 dBm, and a
/// straight line between them.
///
/// There is no official formula, so other apps show different numbers for the same signal.
public func signalPercent(dBm: Int) -> Int {
    let weakest = -100.0, strongest = -30.0
    let fraction = (Double(dBm) - weakest) / (strongest - weakest)
    return Int((min(max(fraction, 0), 1) * 100).rounded())
}
