import Foundation

extension WarpLink {

    /// Claims the referral behind this install for the person who just signed up.
    ///
    /// `signedUp` makes the same call under a clearer name. Use one of the two.
    ///
    /// `installerId` is your own stable id for that person. Calling again with
    /// the same id is safe: the server answers the same claim again rather
    /// than crediting twice.
    ///
    /// A call made while the first-launch check is still open waits for it, up
    /// to 15 seconds, so do not block your next screen on the answer.
    ///
    /// `.none` is an ordinary answer, not an error: there was no referral to
    /// credit. The call fails only when it cannot reach the server or the key
    /// is refused. An empty `installerId`, or one over 128 characters, fails
    /// without a request.
    public static func claimReferral(
        installerId: String,
        completion: @escaping (Result<ReferralClaimResult, WarpLinkError>) -> Void
    ) {
        sendClaim(installerId: installerId, named: "installerId", completion: completion)
    }

    /// Sends the claim that `claimReferral` and `signedUp` share.
    ///
    /// - Parameter name: the id's parameter name, for the failure message.
    static func sendClaim(
        installerId: String,
        named name: String,
        completion: @escaping (Result<ReferralClaimResult, WarpLinkError>) -> Void
    ) {
        // Taken now: it belongs to the configuration this call was made under.
        let store = ReferralServices.evidenceStore
        reportAboutInstall(
            id: installerId, named: name, failure: { completion(.failure($0)) }
        ) { context in
            let evidence = ReferralClaimEvidence.current(
                from: store, now: ReferralServices.now(), installationId: context.installationId
            )
            ReferralBoundedCall.run(
                client: context.client,
                send: { timeout, answer in
                    context.client.claimReferral(
                        installerId: installerId, evidence: evidence, timeout: timeout,
                        onTokenRefused: {
                            guard let token = evidence.recoveryToken else { return }
                            store.clearToken(ifHolding: token)
                        },
                        completion: answer
                    )
                },
                completion: completion
            )
        }
    }
}
