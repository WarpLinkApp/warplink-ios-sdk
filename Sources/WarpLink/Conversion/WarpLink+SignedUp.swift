import Foundation

extension WarpLink {

    /// Reports that this person created an account, so the signup counts for
    /// the link this install came from.
    ///
    /// Call it when the account is created, not at app launch or when an
    /// existing user signs in. `userId` is your own stable id for that person,
    /// the same one you give `trialStarted`: never an email or other personal
    /// data. Calling again with the same id is safe.
    ///
    /// It makes the same call as `claimReferral`, so use one of the two. When a
    /// referral link led to the install, it also records the referral, and the
    /// answer describes it. `.none` means that there was no referral. It does
    /// not say whether the signup was counted.
    ///
    /// A call made while the first-launch check is still open waits for it, up
    /// to 15 seconds, so do not block your next screen on the answer. You can
    /// leave the completion out.
    ///
    /// The call fails only when it cannot reach the server or the key is
    /// refused. An empty `userId`, or one over 128 characters, fails without a
    /// request.
    public static func signedUp(
        userId: String,
        completion: ((Result<ReferralClaimResult, WarpLinkError>) -> Void)? = nil
    ) {
        sendClaim(installerId: userId, named: "userId", completion: completion ?? { _ in })
    }
}
