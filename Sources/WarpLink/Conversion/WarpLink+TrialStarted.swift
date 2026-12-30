import Foundation

extension WarpLink {

    /// Reports that this person started a free trial, so it counts for the link
    /// this install came from.
    ///
    /// Call it when the trial starts, not at app launch. `userId` is your own
    /// stable id for that person, the same one you give `claimReferral`: never
    /// an email or other personal data. Calling again with the same id is safe.
    ///
    /// A call made while the first-launch check is still open waits for it, up
    /// to 15 seconds, so do not block your next screen on the answer. The
    /// completion runs on the main thread once the request was sent; you can
    /// leave it out.
    ///
    /// The call fails only when it cannot reach the server or the key is
    /// refused. An empty `userId`, or one over 128 characters, fails without a
    /// request.
    public static func trialStarted(
        userId: String,
        completion: ((Result<TrialStartedResult, WarpLinkError>) -> Void)? = nil
    ) {
        let answer = completion ?? { _ in }
        // Taken now: it belongs to the configuration this call was made under.
        let store = ReferralServices.evidenceStore
        reportAboutInstall(id: userId, named: "userId", failure: { answer(.failure($0)) }) { context in
            let evidence = ReferralClaimEvidence.current(
                from: store, now: ReferralServices.now(),
                installationId: context.installationId
            )
            ReferralBoundedCall.run(
                client: context.client,
                send: { timeout, attempt in
                    context.client.reportTrial(
                        userId: userId, installId: evidence.installId,
                        installationId: evidence.installationId, timeout: timeout,
                        log: context.log, completion: attempt
                    )
                },
                completion: answer
            )
        }
    }
}
