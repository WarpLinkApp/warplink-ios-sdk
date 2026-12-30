import Foundation

/// What `claimReferral` and `trialStarted` share: both send your id for a
/// person together with what the SDK knows about this install.
extension WarpLink {

    private static let maxUserIdLength = 128

    /// The longest a call waits for the deferred check.
    private static let checkWaitLimit: TimeInterval = 15

    /// Runs `send` for a call that reports `id`.
    ///
    /// It calls `failure` instead, without a request, when the SDK is not
    /// configured or the server would refuse the id. While a deferred check is
    /// in flight, `send` waits for that check's answer or failure, 15 seconds at
    /// most, so the request names the install the check matched.
    ///
    /// - Parameter name: the id's parameter name, for the failure message.
    static func reportAboutInstall(
        id: String,
        named name: String,
        failure: (WarpLinkError) -> Void,
        send: @escaping (ReferralRedeemer.Context) -> Void
    ) {
        guard let context = referralContext() else {
            failure(.notConfigured)
            return
        }
        // The server counts UTF-16 units.
        guard (1...maxUserIdLength).contains(id.utf16.count) else {
            failure(.serverError(
                statusCode: 400,
                message: "\(name) must be 1 to \(maxUserIdLength) characters"
            ))
            return
        }
        afterDeferredCheck { send(context) }
    }

    /// Runs `work` once: at once when no deferred check is in flight, otherwise
    /// when that check is answered, fails or is set aside, or after
    /// `checkWaitLimit`, whichever comes first.
    private static func afterDeferredCheck(_ work: @escaping () -> Void) {
        let call = SingleRun(work)
        lock.lock()
        let waits = deferredCheckInFlight
        if waits { parkedDeferredCompletions.append { _ in call.run() } }
        lock.unlock()
        guard waits else {
            call.run()
            return
        }
        _ = SDKEnvironment.armWatchdog(checkWaitLimit) { call.run() }
    }
}

/// Runs its work for the first `run()` and does nothing after, on any thread.
private final class SingleRun {

    private let lock = NSLock()
    private var work: (() -> Void)?

    init(_ work: @escaping () -> Void) {
        self.work = work
    }

    func run() {
        lock.lock()
        let pending = work
        work = nil
        lock.unlock()
        pending?()
    }
}
