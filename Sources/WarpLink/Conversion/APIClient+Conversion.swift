import Foundation

extension APIClient {

    /// Reports that `userId` started a free trial on this install.
    ///
    /// The server counts one trial for a user, so a retried request cannot
    /// count twice. `log` gets the server's reason when nothing was counted.
    @discardableResult
    func reportTrial(
        userId: String,
        installId: String?,
        installationId: String,
        timeout: TimeInterval,
        log: Logger?,
        completion: @escaping (Result<TrialStartedResult, WarpLinkError>) -> Void
    ) -> HTTPTask {
        guard let url = URL(string: "\(baseURL)/conversions") else {
            completion(.failure(.serverError(statusCode: 0, message: "Invalid URL")))
            return CompletedHTTPTask()
        }
        var body = [
            "event": "trial", "user_id": userId, "platform": "ios", "installation_id": installationId,
        ]
        if let bundleIdentifier = bundleIdentifier, !bundleIdentifier.isEmpty {
            body["app_bundle_id"] = bundleIdentifier
        }
        body["install_id"] = installId
        var request = makeAttributionRequest(url: url, tapId: nil, timeout: timeout)
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            completion(.failure(.decodingError(error)))
            return CompletedHTTPTask()
        }
        return transport.send(request) { data, response, error in
            let result: Result<TrialStartedResult, WarpLinkError>
            if let failure = ReferralHTTP.failure(data: data, response: response, error: error) {
                result = .failure(failure.error)
            } else {
                result = .success(TrialStartedResult.decode(data: data, log: log))
            }
            SDKEnvironment.deliver { completion(result) }
        }
    }
}
