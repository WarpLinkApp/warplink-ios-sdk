import Foundation

extension WarpLink {

    /// Resolve an incoming Universal Link URL to a deep link (manual/advanced).
    ///
    /// Most apps don't need this: with `autoDeepLinkHandling` on (default),
    /// deliver links via `WarpLink.continue(_:)` / `WarpLink.open(_:)` and read
    /// results from `onLink`. Use this when you want the result inline.
    public static func handleDeepLink(
        _ url: URL,
        completion: @escaping (Result<WarpLinkDeepLink, WarpLinkError>) -> Void
    ) {
        performResolve(url, completion: completion)
    }

    /// Deliver a `URL` to the SDK (host one-liner, e.g. SwiftUI `.onOpenURL`).
    ///
    /// Resolves the link and routes the result to `onLink`. Returns `true` if
    /// the URL was a WarpLink link the SDK will handle. No-op (returns `false`)
    /// when `autoDeepLinkHandling` is disabled.
    @discardableResult
    public static func open(_ url: URL) -> Bool {
        guard isConfigured else { return false }
        lock.lock(); let auto = options?.autoDeepLinkHandling ?? true; lock.unlock()
        guard auto else { return false }
        guard isWarpLinkURL(url) else { return false }
        if shouldSuppressDuplicate(url) { return true }

        // Bumps the generation and stops whatever the previous tap still has on
        // the wire. Ignoring the older attempt is not enough: its connection
        // would stay open for the whole of its timeout.
        let generation = supersedeInFlightTap()
        performResolve(url, generation: generation) { result in
            // A newer tap arrived while this one was retrying. One tap means one
            // delivery, so the superseded one stays silent. `dispatchToOnLink`
            // is not an option for this: it takes an optional link and this
            // completion does not, so `.success(nil)` would not compile.
            guard isCurrentTap(generation) else { return }
            dispatchToOnLink(result.map { Optional($0) })
        }
        return true
    }

    /// Whether `url` is a WarpLink Universal Link this SDK would claim: a host
    /// in the known link-domain set AND a path that carries a slug (exactly one
    /// segment).
    ///
    /// This is the check `open(_:)` already makes, exposed. `open(_:)` asks it
    /// before it touches anything else, so a URL it refuses never reaches
    /// `shouldSuppressDuplicate`, never claims a tap, and never supersedes a
    /// link still resolving. `performResolve` refuses the same set with
    /// `WarpLinkError.invalidURL`.
    ///
    /// Exposed because a host that forwards every incoming URL, an app with its
    /// own router or the React Native bridge, has to ask the same question at
    /// the same point. Learning it afterwards from an `invalidURL` failure is
    /// too late to undo state a claim has already changed.
    ///
    /// Pure: it reads the known-domain set and returns. It resolves nothing,
    /// claims nothing, and touches no network. It does not require
    /// `configure(apiKey:options:)`, and deliberately does not check
    /// `autoDeepLinkHandling`: it answers what the URL is, not what the SDK
    /// would do with it.
    ///
    /// Before `configure(apiKey:options:)` the known set is the default domain
    /// alone, `aplnk.to`, which is what `localDomains` starts with. A link on a
    /// custom domain therefore reads as false until `configure` has declared it
    /// (`WarpLinkOptions.linkDomains` or the `WarpLinkDomains` Info.plist array)
    /// or `/sdk/validate` has returned it.
    public static func isWarpLinkURL(_ url: URL) -> Bool {
        url.isWarpLinkUniversalLink(domains: knownDomains())
    }

    /// Deliver an `NSUserActivity` (Universal Link) to the SDK (host one-liner,
    /// e.g. from `application(_:continue:restorationHandler:)`).
    @discardableResult
    public static func `continue`(_ userActivity: NSUserActivity) -> Bool {
        guard let url = userActivity.webpageURL else { return false }
        return open(url)
    }

    // MARK: - Internal

    /// Shared resolution primitive used by both the manual `handleDeepLink`
    /// path and the auto `open`/`continue` path.
    ///
    /// - Parameter generation: the tap generation this resolve belongs to, or
    ///   nil for a manual caller. A manual caller is never superseded: it asked
    ///   about one URL and is owed an answer.
    static func performResolve(
        _ url: URL,
        generation: Int? = nil,
        completion: @escaping (Result<WarpLinkDeepLink, WarpLinkError>) -> Void
    ) {
        guard isConfigured else {
            completion(.failure(.notConfigured))
            return
        }
        guard url.isWarpLinkUniversalLink(domains: knownDomains()),
              let slug = url.warpLinkSlug else {
            SDKEnvironment.deliver { completion(.failure(.invalidURL)) }
            return
        }

        lock.lock(); let client = apiClient; let log = logger; lock.unlock()

        guard let client = client else {
            SDKEnvironment.deliver { completion(.failure(.notConfigured)) }
            return
        }

        log?.log("Resolving Universal Link: \(url.absoluteString)")
        retryResolve(url, slug: slug, client: client, generation: generation) { result in
            deliverResolved(
                result, url: url, generation: generation, log: log, completion: completion
            )
        }
    }
}
