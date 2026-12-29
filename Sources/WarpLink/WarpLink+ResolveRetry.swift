import Foundation

extension WarpLink {

    /// Ask the server for `slug` up to `RetryPolicy.maxAttempts` times.
    ///
    /// Kept apart from `performResolve` to hold both under the function length cap.
    static func retryResolve(
        _ url: URL,
        slug: String,
        client: APIClient,
        generation: Int?,
        completion: @escaping (Result<LinkResolutionResponse, WarpLinkError>) -> Void
    ) {
        // The folded host, so the domain sent to the resolve endpoint is spelled
        // the way the link was stored rather than the way iOS handed it over.
        let domain = url.warpLinkHost ?? defaultDomain
        // The raw query, encoded once by the client for transport, so the
        // server's single decode hands its query parser the same bytes a
        // browser sends and both paths reshape the link's URLs identically.
        let params = URLComponents(
            url: url, resolvingAgainstBaseURL: false
        )?.percentEncodedQuery
        // One id for this tap, minted once and repeated on every attempt.
        // Without it a retried attempt whose response was lost would bill a
        // second click for one tap.
        let tapId = UUID().uuidString

        BoundedRetry.run(
            isCurrent: { isCurrentTap(generation) },
            attempt: { number, done in
                let timeout = RetryPolicy.timeout(forAttempt: number)
                // EVERY attempt is bounded, the first included, and bounded in
                // WALL TIME rather than only between bytes. The SDK sets no
                // timeout of its own anywhere in Sources/, so an unbounded first
                // attempt inherits URLSession's 60 second default; and
                // `timeoutInterval` alone never ends an attempt that keeps
                // receiving bytes, so the watchdog is what makes the budget hold
                // for every failure shape rather than only for a silent one.
                //
                // And a timed-out or OS-cancelled attempt drops its connection,
                // or on HTTP/2 the retry rides the same dead connection it
                // failed on.
                let task = AttemptWatchdog.bound(
                    timeout: timeout,
                    completion: done,
                    discardConnection: { client.transport.discardConnections() }
                ) { answer in
                    client.resolveLink(
                        slug: slug, domain: domain, params: params, tapId: tapId,
                        timeout: timeout, completion: answer
                    )
                }
                // Recorded so a newer tap can cancel this attempt rather than
                // merely ignore its answer.
                setInFlightTap(task, generation: generation)
            },
            completion: completion
        )
    }

    /// Named `deliverResolved` rather than `deliver` so nothing reads as a call
    /// to `SDKEnvironment.deliver`, which does something else.
    static func deliverResolved(
        _ result: Result<LinkResolutionResponse, WarpLinkError>,
        url: URL,
        generation: Int?,
        log: Logger?,
        completion: @escaping (Result<WarpLinkDeepLink, WarpLinkError>) -> Void
    ) {
        switch result {
        case let .success(response):
            log?.log("Resolved link: \(response.slug)")
            ReferralServices.remember(openToken: response.recoveryToken)
            completion(.success(deepLink(from: response)))
        case let .failure(error):
            log?.log("Failed to resolve link: \(error.localizedDescription)")
            // A failed resolve drops its claim, as on Android, so a user's own
            // re-tap inside the dedupe window is not swallowed and the link is
            // not lost. Released here, where every attempt has already been
            // spent. Only on failure: a successful resolve keeps its claim,
            // which is what stops a double delivery.
            //
            // And only while THIS tap still owns the claim. A re-tap of the
            // same link past the window stamps a fresh claim and cancels this
            // one, so the URL guard inside `releaseDuplicateClaim` cannot tell
            // the two apart: it sees its own URL and clears the newer tap's
            // claim. The newer tap's duplicate then gets through, supersedes it
            // and resolves again under a NEW tap id, which bills a second click
            // for one tap. The tap id cannot collapse that, because the second
            // resolve mints its own.
            if isCurrentTap(generation) {
                releaseDuplicateClaim(url)
            }
            completion(.failure(error))
        }
    }

    static func deepLink(from response: LinkResolutionResponse) -> WarpLinkDeepLink {
        WarpLinkDeepLink(
            linkId: response.id,
            destination: response.destinationUrl,
            deepLinkUrl: response.iosUrl,
            customParams: response.customParams,
            isDeferred: false,
            matchType: .deterministic,
            matchConfidence: 1.0,
            // Resolved straight from the link, so the answer is certain.
            // Android's LinkResolver reports the same.
            matchGuaranteed: true
        )
    }
}
