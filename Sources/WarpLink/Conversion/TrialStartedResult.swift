import Foundation

/// The answer to `WarpLink.trialStarted(userId:completion:)`.
///
/// All three are ordinary answers, not errors.
public enum TrialStartedResult: String, Equatable, Sendable {
    /// The trial was counted for the link this install came from.
    case counted
    /// The trial of this user was counted before.
    case alreadyCounted = "already_counted"
    /// Nothing was counted: counting free trials is off for this app in the
    /// dashboard, or no WarpLink link led to this install. With debug logging
    /// on, the SDK logs which.
    case notCounted = "not_counted"

    /// The server's reasons for not counting. Only these reach the debug log, so
    /// no other text of an answer can.
    private static let causes = [
        "not_set_up": "counting is off for this app in the dashboard",
        "no_install": "no WarpLink link led to this install",
    ]

    /// Reads the 200 body. A status this version cannot read is `notCounted`,
    /// since a trial report must never fail the trial that triggered it. The
    /// server's reason for not counting goes to `log`.
    static func decode(data: Data?, log: Logger?) -> TrialStartedResult {
        guard let data = data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = json["status"] as? String
        else { return .notCounted }
        let result = TrialStartedResult(rawValue: status) ?? .notCounted
        if result == .notCounted, let reason = json["reason"] as? String, let cause = causes[reason] {
            log?.log("Trial not counted (\(reason)): \(cause)")
        }
        return result
    }
}
