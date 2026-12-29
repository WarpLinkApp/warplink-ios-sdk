import Foundation

/// The `error` object of an API error body, `{"error":{"code":...,"message":...}}`.
///
/// Both fields are nil when the refusal carried no body, or one this SDK cannot
/// read: a malformed refusal must degrade to the generic mapping, never throw.
struct APIErrorBody {

    /// A 403: the SDK key is tied to a different app than the one asking.
    static let keyAppMismatchCode = "KEY_APP_MISMATCH"

    let code: String?
    let message: String?

    init(data: Data?) {
        let object = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        let error = object?["error"] as? [String: Any]
        code = error?["code"] as? String
        message = error?["message"] as? String
    }
}
