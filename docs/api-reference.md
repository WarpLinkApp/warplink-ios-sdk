# API Reference

Complete reference for all public types and methods in the WarpLink iOS SDK.

## WarpLink

The main entry point for the SDK. All methods are static.

```swift
public final class WarpLink
```

### Properties

#### `sdkVersion`

```swift
public static let sdkVersion: String // "1.6.0"
```

The current SDK version string.

#### `isConfigured`

```swift
public static var isConfigured: Bool { get }
```

Whether the SDK has been configured via `configure(apiKey:options:)`. Thread-safe.

#### `isApiKeyValid`

```swift
public static var isApiKeyValid: Bool? { get }
```

The server's API-key validation verdict: `true` (valid), `false` (rejected/revoked), or `nil` (not yet determined). The SDK also logs a `[WarpLink] WARNING:` line when the key is rejected, even when `debugLogging` is off. Thread-safe.

#### `attributionResult`

```swift
public static var attributionResult: WarpLinkDeepLink? { get }
```

The cached deep link from the last completed deferred attribution check, or `nil`. Thread-safe.

#### `isAttributionComplete`

```swift
public static var isAttributionComplete: Bool { get }
```

Whether the deferred check has finished for this install.

#### `lastTetherTestReceipt`

```swift
public static var lastTetherTestReceipt: String? { get }
```

The receipt of the last [Tether](https://warplink.app/docs/tether) test code the server took. The SDK forgets it when the app starts, and `clearAttribution()` clears it.

### Methods

#### `configure(apiKey:options:)`

```swift
public static func configure(
    apiKey: String,
    options: WarpLinkOptions? = nil
)
```

Configure the SDK with your SDK key. Must be called before any other SDK methods. Call it once, as early as possible. A second call with the same key and equal options keeps the running session and its check, and only takes the new `onLink`. A different key or different options start a new session.

**Parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `apiKey` | `String` | Your WarpLink **SDK key**, not an API key. Must match `wl_live_`/`wl_test_` + 32 alphanumeric characters. An API key resolves links but cannot record install attribution. |
| `options` | `WarpLinkOptions?` | Optional configuration. Defaults to all-features-on with no `onLink`. |

**Behavior:**
- Validates the SDK key format locally. If invalid, it reports `WarpLinkError.invalidApiKeyFormat` to `options.onLink`, always logs a warning, and returns without configuring.
- Initializes internal components and performs async server-side validation via `/sdk/validate`, caching the result for 24 hours. The validate response also supplies the org's verified link domains, which the SDK caches so custom-domain Universal Links resolve.
- Establishes the set of link domains synchronously: `aplnk.to`, plus `options.linkDomains`, plus the `WarpLinkDomains` Info.plist array. The server's list is added to that set when it arrives. Declare your app's `yourapp.aplnk.to` address and any custom domain in one of the two local places if a link on it has to resolve on a first launch, before the network has answered.
- If `options.autoDeferredCheck` is `true` (default), runs the deferred deep link check and routes the result to `options.onLink`.

**Example:**

```swift
WarpLink.configure(
    apiKey: "wl_live_yoursdkkeyhere000000000000000000",
    options: WarpLinkOptions(onLink: { result in /* cold, warm, or deferred */ })
)
```

---

#### `open(_:)`

```swift
@discardableResult
public static func open(_ url: URL) -> Bool
```

Deliver a `URL` to the SDK (host one-liner, e.g. SwiftUI `.onOpenURL`). Resolves the link and routes the result to `onLink`. Returns `true` if the URL was a WarpLink link the SDK will handle: a WarpLink domain **and** a path of exactly one segment, which is what a slug always is. No-op (returns `false`) when `autoDeepLinkHandling` is disabled, the URL is not on a WarpLink domain, or the path has more than one segment. Universal Links are registered for the whole domain, so pass every URL here and route the ones that return `false` with your own router.

```swift
.onOpenURL { WarpLink.open($0) }
```

---

#### `continue(_:)`

```swift
@discardableResult
public static func `continue`(_ userActivity: NSUserActivity) -> Bool
```

Deliver an `NSUserActivity` (Universal Link) to the SDK. Extracts `webpageURL` and forwards to `open(_:)`.

```swift
func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    WarpLink.continue(userActivity)
}
```

---

#### `isWarpLinkURL(_:)`

```swift
public static func isWarpLinkURL(_ url: URL) -> Bool
```

Whether a URL is a WarpLink link: a known link host and a path of exactly one segment. It resolves nothing and sends no request.

---

#### `handleDeepLink(_:completion:)`

```swift
public static func handleDeepLink(
    _ url: URL,
    completion: @escaping (Result<WarpLinkDeepLink, WarpLinkError>) -> Void
)
```

Resolve an incoming Universal Link URL and get the result inline (manual/advanced use). Independent of `autoDeepLinkHandling`. **Completion is always called on the main thread.**

**Errors:** `.notConfigured`, `.invalidURL`, `.linkNotFound`, `.passwordRequired`, `.networkError`, `.serverError`, `.invalidApiKey`, `.decodingError`.

---

#### `checkDeferredDeepLink(completion:)`

```swift
public static func checkDeferredDeepLink(
    completion: @escaping (Result<WarpLinkDeepLink?, WarpLinkError>) -> Void
)
```

Run the deferred deep link check on demand (called for you when `autoDeferredCheck` is on). Returns `.success(nil)` when there is no match. **Completion is always called on the main thread.**

**Behavior:**
- Runs the attribution match until it completes (a definitive server response). After completion, returns the cached result without a network call.
- A failed attempt (e.g. offline) is not treated as complete, so a later call retries. The completion marker is scoped to one install, so a reinstall runs the check again and reports itself with `is_reinstall`.
- A matched deep link has `isDeferred: true` plus `matchType`, `matchConfidence`, and `matchGuaranteed`.

**Errors:** `.notConfigured`, `.networkError`, `.serverError`, `.invalidApiKey`, `.keyAppMismatch`, `.decodingError`.

---

#### `deferredCheckStatus`

```swift
public static var deferredCheckStatus: DeferredCheckStatus { get }
```

Where the deferred check stands for this install. Use it to tell a skipped check from a check that found no link. It sends no request. Every state except `.checking` comes from what the SDK stored, so a relaunch keeps it.

| State | Meaning |
|-------|---------|
| `.notChecked` | No check has finished for this install yet. Also reported when a check failed and its wait has passed, so the next one may send. |
| `.checking` | A check is running, or waiting for the app to come to the foreground. |
| `.matched` | The check finished and found a link. |
| `.noMatch` | The check finished and found no link. |
| `.waiting(retryAt: Date)` | An earlier check failed. The next one is allowed from `retryAt`. |
| `.skippedOldInstall` | The install is older than the server's limit (30 days by default), so no request is sent. |
| `.stopped` | The SDK gave up after the server's give-up time (3 days after the first failed check by default). No request is sent. |

A `wl_test_` key never reports `.waiting`, `.skippedOldInstall` or `.stopped`.

---

#### `redeemInvitation(text:completion:)`

```swift
public static func redeemInvitation(
    text: String,
    completion: @escaping (Result<WarpLinkDeepLink?, WarpLinkError>) -> Void
)
```

Redeems a referral invitation the person pasted. Call it from a user action, with the text the system paste control hands you. This call reads nothing from the clipboard. `.success(nil)` means the text was not an invitation or matched nothing. An invalid or expired invitation fails with `.serverError` and a message that says how to open the link again. After a network failure the SDK keeps the invitation and tries again on a later launch.

**Errors:** `.notConfigured`, `.serverError`, `.networkError`, `.invalidApiKey`, `.keyAppMismatch`.

---

#### `readTether(completion:)`

```swift
public static func readTether(
    completion: @escaping (Result<TetherReadResult, WarpLinkError>) -> Void
)
```

[Tether](https://warplink.app/docs/tether) carries a tapped link through the App Store on the clipboard. This call reads the code now and sends it to the server. It works in every `tetherReadMode`. iOS may show its paste prompt, and the person can refuse it. Only text that is a WarpLink code is sent. The completion runs on the main thread. See [TetherReadResult](#tetherreadresult).

**Errors:** `.notConfigured`, `.invalidApiKey`, `.keyAppMismatch`, `.networkError`, and `.serverError` for a refused code, for example one that is invalid or expired.

---

#### `clearAttribution()`

```swift
@discardableResult
public static func clearAttribution() -> Result<Void, WarpLinkError>
```

Forgets this install's attribution, so you can test a first launch again without deleting the app. It clears the cached match, the attempt and completed markers and any held referral invitation. Server records are not deleted.

For testing only. With a `wl_live_` key it does nothing and returns `.success`. With a `wl_test_` key and `autoDeferredCheck` on, a new check starts and a match reaches `onLink`.

**Errors:** `.notConfigured` before `configure`, and `.decodingError` when a stored item could not be deleted. Calling it again is safe.

---

#### `claimReferral(installerId:completion:)`

```swift
public static func claimReferral(
    installerId: String,
    completion: @escaping (Result<ReferralClaimResult, WarpLinkError>) -> Void
)
```

Credits the referral behind this install to the person who just signed up. `installerId` is your own stable id for that person, 1 to 128 characters, never an email or other personal data. Calling again with the same id is safe: the referral is never credited twice.

A call made while the first-launch check is still open waits for it, up to 15 seconds, so do not block your next screen on the answer.

`.none` is an ordinary answer, not an error: there was no referral to credit. The call fails when the SDK is not configured, the id is empty or too long, the key is refused, or the server cannot be reached after its retries. The completion runs on the main thread once the request was sent.

The answer is a [ReferralClaimResult](#referralclaimresult).

**Errors:** `.notConfigured`, `.networkError`, `.serverError`, `.invalidApiKey`, `.keyAppMismatch`.

---

#### `signedUp(userId:completion:)`

```swift
public static func signedUp(
    userId: String,
    completion: ((Result<ReferralClaimResult, WarpLinkError>) -> Void)? = nil
)
```

Reports that a person created an account, so the signup counts for the link this install came from. Call it when the account is created, not at app launch or when an existing user signs in. The completion is optional and runs on the main thread.

`userId` is your own stable id for that person, 1 to 128 characters. Use the same id you give `trialStarted`, never an email or other personal data. Calling again with the same id is safe.

It makes the same report as `claimReferral`, so use one of the two. The answer is a `ReferralClaimResult` and describes the referral, if a referral link led to the install. `.none` means that there was no referral. It does not say whether the signup was counted.

The call fails for the same reasons as `trialStarted`. A call made while the first-launch check is still open waits for it, up to 15 seconds, so do not block your next screen on the answer.

---

#### `trialStarted(userId:completion:)`

```swift
public static func trialStarted(
    userId: String,
    completion: ((Result<TrialStartedResult, WarpLinkError>) -> Void)? = nil
)
```

Reports that a person started a free trial, so the trial counts for the link this install came from. Call it when the trial starts, not at app launch.

`userId` is your own stable id for that person, 1 to 128 characters. Use the same id you give `signedUp`, never an email or other personal data. Calling again with the same id is safe.

| `TrialStartedResult` | Meaning |
|---|---|
| `.counted` | The trial was counted. |
| `.alreadyCounted` | The trial of this user was counted before. |
| `.notCounted` | Nothing was counted: counting free trials is off for this app in the dashboard, or no WarpLink link led to this install. |

The call fails when the SDK is not configured, the id is empty or too long, the key is refused, or the server cannot be reached after its retries. A call made while the first-launch check is still open waits for it, up to 15 seconds, so do not block your next screen on the answer. The completion runs on the main thread once the request was sent.

---

## ReferralClaimResult

```swift
public struct ReferralClaimResult: Equatable, Sendable
```

| Property | Type | Description |
|----------|------|-------------|
| `status` | `Status` | `.claimed`, `.flagged`, `.ignored` or `.none`. |
| `referralId` | `String?` | The referral's id. `nil` for `.none`. |
| `linkId`, `linkUrl` | `String?` | The link the referral came from. |
| `matchMethod` | `MatchMethod?` | How the referral was matched. |
| `isExact` | `Bool` | `true` when the match rests on exact evidence. |
| `matchConfidence` | `Double?` | The confidence of an estimated match. |
| `flags` | `[String]` | Reasons for review, for example `outside_window`. |
| `duplicateOf` | `String?` | For `.ignored`, the referral that was recorded first. |
| `updated` | `Bool` | `true` when this call replaced an estimate with an exact match. |
| `replayState` | `ReplayState?` | `.original` or `.replayed`. |

---

## WarpLinkPasteButton and WarpLinkUIPasteButton

```swift
public struct WarpLinkPasteButton: View   // SwiftUI, iOS 16
public final class WarpLinkUIPasteButton: UIView   // UIKit, iOS 16
```

Both wrap the system paste control, so the SDK reads the clipboard only when the person taps.

- `WarpLinkPasteButton(onResult:)` accepts a referral invitation or a Tether code and reports a `Result<WarpLinkDeepLink?, WarpLinkError>`.
- `WarpLinkPasteButton(onResult:onTether:)` also reports each tap as a `TetherReadResult`.
- `WarpLinkUIPasteButton(configuration:onResult:)` is the UIKit view. Both arguments are optional. It has the same `onResult` and `onTether` properties.

---

## WarpLinkAppDelegate / WarpLinkSceneDelegate

Drop-in host delegates that forward incoming Universal Links to the SDK. No swizzling. Use directly, subclass, or copy the forwarding lines into your own delegate.

```swift
open class WarpLinkAppDelegate: UIResponder, UIApplicationDelegate
open class WarpLinkSceneDelegate: UIResponder, UIWindowSceneDelegate
```

- `WarpLinkAppDelegate` forwards `application(_:continue:restorationHandler:)` and `application(_:open:options:)`.
- `WarpLinkSceneDelegate` forwards `scene(_:willConnectTo:options:)` (cold launch), `scene(_:continue:)` (warm), and `scene(_:openURLContexts:)`.

Available on UIKit platforms.

---

## WarpLinkOptions

Configuration options for the SDK. Every feature is on by default (opt-out).

```swift
public struct WarpLinkOptions: Sendable
```

### Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `apiEndpoint` | `String` | `"https://api.warplink.app/v1"` | The API endpoint URL. |
| `debugLogging` | `Bool` | `false` | Enable `[WarpLink]` console logging. |
| `autoDeepLinkHandling` | `Bool` | `true` | Auto-resolve links from `open(_:)`/`continue(_:)` and route to `onLink`. Disable to use `handleDeepLink` yourself. |
| `autoDeferredCheck` | `Bool` | `true` | Auto-run the deferred check from `configure()` and route to `onLink`. Disable to call `checkDeferredDeepLink` yourself. |
| `linkDomains` | `[String]` | `[]` | Your link domains, e.g. `["yourapp.aplnk.to", "links.yourbrand.com"]`. Recognized the moment `configure()` returns, so a link on a custom domain resolves on a first launch. Added to `aplnk.to` and to the server's list, never substituted for them. Bare hosts and full URLs both work. |
| `tetherReadMode` | `TetherReadMode` | `.pasteButton` | How the SDK reads a Tether code from the clipboard. See [TetherReadMode](#tetherreadmode). |
| `onLink` | `(@MainActor @Sendable (Result<WarpLinkDeepLink?, WarpLinkError>) -> Void)?` | `nil` | Single sink for all resolved links (cold, warm, deferred). Only a match or an error is delivered; a deferred no-match is suppressed, not dispatched to the sink. Runs on the main actor, so it can call `@MainActor` code. The `onLink` property you read back is a plain `@Sendable` closure that runs your handler on the main actor. |

### Initializer

```swift
public init(
    apiEndpoint: String = "https://api.warplink.app/v1",
    debugLogging: Bool = false,
    autoDeepLinkHandling: Bool = true,
    autoDeferredCheck: Bool = true,
    linkDomains: [String] = [],
    tetherReadMode: TetherReadMode = .pasteButton,
    onLink: (@MainActor @Sendable (Result<WarpLinkDeepLink?, WarpLinkError>) -> Void)? = nil
)
```

**Example:**

```swift
// The common shape: just a sink.
let options = WarpLinkOptions(onLink: handleLink)

// Opt out of everything and drive it manually.
let manual = WarpLinkOptions(autoDeepLinkHandling: false, autoDeferredCheck: false)

// A custom link domain, known before the network answers.
let custom = WarpLinkOptions(linkDomains: ["yourapp.aplnk.to", "links.yourbrand.com"], onLink: handleLink)
```

### Declaring link domains in the Info.plist

The alternative to `linkDomains`, for teams that keep configuration out of code.
Add a `WarpLinkDomains` array of strings to your target's Info.plist:

```xml
<key>WarpLinkDomains</key>
<array>
    <string>yourapp.aplnk.to</string>
    <string>links.yourbrand.com</string>
</array>
```

Both sources are read, and both are additive. Each entry may be a bare host or a
full URL; entries are trimmed and lowercased, and a URL is reduced to its host.

---

## WarpLinkDeepLink

Resolved deep link data returned by the SDK. Conforms to `Codable`, `Sendable`, and `Equatable`.

```swift
public struct WarpLinkDeepLink: Codable, Sendable, Equatable
```

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `linkId` | `String` | The unique identifier of the link. |
| `destination` | `String` | The resolved destination URL. |
| `deepLinkUrl` | `String?` | The iOS-specific deep link URL (e.g., `myapp://path`), if configured. |
| `customParams` | `[String: JSONValue]` | On a tap, the query parameters of the link's destination URL, as strings. A first-launch match can carry none. |
| `isDeferred` | `Bool` | Whether this deep link was resolved via deferred attribution. |
| `matchType` | `MatchType?` | The type of attribution match (`deterministic` or `probabilistic`). |
| `matchConfidence` | `Double?` | The confidence score of the attribution match (0.0 to 1.0). |
| `matchGuaranteed` | `Bool` | `true` only when the match was deterministic. Use it, like `matchConfidence`, to pick the destination to route to, not as a credential: a probabilistic match is an estimate from device signals, namely the IP address and language, with time zone when available, so use it to route the user, not to identify them. Authenticate the user and check authorization separately before anything sensitive. |
| `attributionId` | `String?` | A stable id for this attribution. Send it to your backend to claim a referral from there. |
| `matchMethod` | `MatchMethod?` | How the match was made. `nil` for a value this SDK does not know. |
| `evidenceClass` | `EvidenceClass?` | How strong the evidence is. `nil` is never read as exact. |
| `replayState` | `ReplayState?` | Whether this is the first answer for the match or a repeat. |
| `capturedParams` | `[String: JSONValue]` | The allowed parameters captured when the link was tapped. Empty when there are none. |
| `tappedAt` | `String?` | When the link was tapped, as the server wrote it. |

### Working with `customParams`

`customParams` is `[String: JSONValue]`. `JSONValue` is a `Codable`/`Sendable` JSON wrapper. This is what makes `WarpLinkDeepLink` persistable and thread-safe (the old `[String: Any]` was neither). Read values with the typed accessors:

```swift
if case .success(let deepLink?) = result {
    let productId = deepLink.customParams["product_id"]?.stringValue
    let discount  = deepLink.customParams["discount"]?.stringValue.flatMap(Double.init)  // query values are text
    let featured  = deepLink.customParams["featured"]?.stringValue == "true"
}
```

---

## JSONValue

A `Codable`/`Sendable` JSON value type used for `customParams`.

```swift
public enum JSONValue: Codable, Sendable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null
}
```

### Accessors

| Accessor | Returns |
|----------|---------|
| `stringValue` | `String?` |
| `intValue` | `Int?` (coerces from `.double`) |
| `doubleValue` | `Double?` (coerces from `.int`) |
| `boolValue` | `Bool?` |
| `arrayValue` | `[JSONValue]?` |
| `objectValue` | `[String: JSONValue]?` |
| `foundationValue` | `Any` (the value as plain `String`, `Int`, `Double`, `Bool`, dictionary, array or `NSNull`) |

---

## MatchType

The type of attribution match used to resolve a deferred deep link.

```swift
public enum MatchType: String, Codable, Sendable
```

| Case | Description |
|------|-------------|
| `.deterministic` | Resolved from a tapped link, or matched by a Tether code or referral invitation (on Android, by the Play Install Referrer). Confidence is 1.0 and `matchGuaranteed` is `true`. |
| `.probabilistic` | Matched via a server-side match key (first-install). Confidence is 0.20 to 0.85 by time since click, reduced further when the match key bucket was ambiguous or the click IP was widely shared. `matchGuaranteed` is always `false`. |

See [Attribution](attribution.md) for details on confidence scores.

---

## MatchMethod, EvidenceClass and ReplayState

```swift
public enum MatchMethod: String, Codable, Sendable {
    case installToken, androidReferrer, referrer, deviceId, linkOpen, probabilistic
}
public enum EvidenceClass: String, Codable, Sendable {
    case exact, estimated, legacyLink
}
public enum ReplayState: String, Codable, Sendable {
    case original, replayed
}
```

---

## TetherReadMode

```swift
public enum TetherReadMode: String, Sendable, CaseIterable
```

| Case | Meaning |
|------|---------|
| `.pasteButton` | The default. The SDK reads the clipboard only when the person taps the paste button. |
| `.automatic` | The SDK reads the clipboard once during the first-launch check. iOS may show its paste prompt then. |
| `.onCall` | The SDK reads the clipboard only when your app calls `readTether(completion:)`. |

## TetherReadResult

```swift
public enum TetherReadResult: Sendable, Equatable
```

| Case | Meaning |
|------|---------|
| `.matched(WarpLinkDeepLink)` | The code led to a link. |
| `.noCode(TetherMissReason)` | No code was read, so nothing was sent. |
| `.unusable` | A code was sent and it led to no link. Let the person continue. |
| `.test(receipt: String?)` | A test code reached the server. Nothing was recorded. |

`TetherMissReason` has the cases `pasteNotAllowed`, `clipboardEmpty`, `inAppBrowser`, `expired`, `otherApp`, `linkEnded` and `olderSdk`.

---

## WarpLinkError

Typed errors for all SDK operations. Conforms to `Error` and `LocalizedError`.

```swift
public enum WarpLinkError: Error, LocalizedError
```

| Case | Description |
|------|-------------|
| `.notConfigured` | SDK used before `configure()` was called. |
| `.invalidApiKeyFormat` | SDK key format is invalid (`wl_live_`/`wl_test_` + 32 alphanumeric). |
| `.invalidApiKey` | SDK key was rejected by the server. It was revoked, mistyped, or is an API key. |
| `.keyAppMismatch` | The SDK key is valid but tied to a different app. Use the SDK key created for this app. |
| `.networkError(Error)` | Network request failed with an underlying error. |
| `.serverError(statusCode: Int, message: String)` | API returned an error response. An expired link is status code 410. |
| `.invalidURL` | The URL is not a valid WarpLink Universal Link. |
| `.linkNotFound` | The link was not found (404) or is no longer active. |
| `.passwordRequired` | The link is password protected, so it resolves to no destination and no platform URLs. |
| `.decodingError(Error)` | Response parsing failed. `clearAttribution()` also returns it, with the message "Could not clear stored attribution data.", when a stored item could not be deleted. |

Each case provides a localized description via `errorDescription`. See [Error Handling](error-handling.md) for recommended recovery actions.

## Thread Safety

- `WarpLink.isConfigured`, `isApiKeyValid`, and `attributionResult` are thread-safe (protected by `NSLock`).
- `onLink` and all completion handlers (`handleDeepLink`, `checkDeferredDeepLink`) are dispatched to the **main thread**. `onLink` is a `@MainActor` closure.
- `WarpLink.deferredCheckStatus` is thread-safe and sends no request.
- The SDK adds a light dedupe so the same URL delivered twice in a short window (auto delegate + a manual call) dispatches once.
- `configure()` can be called from any thread. Call it once during app initialization. A repeat call with the same key and options keeps the running session and only replaces `onLink`.
