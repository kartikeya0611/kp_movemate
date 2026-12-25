import Foundation
import WorkoutCore

/// Sends the app's requests to the inbox over the internet. Keeps nothing: no cookies, no cache.
struct URLSessionInboxTransport: InboxTransport {
    /// Seconds without any answer before a request fails.
    private static let timeout: TimeInterval = 15
    /// Seconds for a whole request, so that an inbox that answers in drips can't hold up syncing for good.
    private static let longestRequest: TimeInterval = 60

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = longestRequest
        return URLSession(configuration: configuration)
    }()

    let address: InboxAddress

    func post(_ path: String, body: Data) async throws(InboxError) -> Data {
        var request = URLRequest(url: address.url.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(address.key)", forHTTPHeaderField: "Authorization")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: request, delegate: RedirectRefusal())
        } catch {
            throw .unavailable
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 401: throw .refusedKey
        case 404: throw .notFound
        default: throw .unavailable
        }
    }
}

/// A redirect could take the key and the workouts to another address. Refused, it is an answer like any other
/// that isn't a 200.
private final class RedirectRefusal: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
