import Foundation
import os

// HTTP client over URLSession with OAuth 1.0a signing. All methods are
// `async throws -> T` and return `CCError` on failure. The SDK owns its own
// URLSession (separate from URLSession.shared) so we can set our own request
// timeouts.
public nonisolated final class CCHTTPClient: Sendable {

    public enum Method: String, Sendable {
        case GET, POST, PUT, DELETE
    }

    public enum APIVersion: Sendable {
        case v2, v4
    }

    public struct EmptyResponse: Codable, Sendable {}

    private let configuration: CCConfiguration
    private let signer: CCOAuthSigner
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public init(configuration: CCConfiguration) {
        self.configuration = configuration
        self.signer = CCOAuthSigner(configuration: configuration)
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
        self.decoder = JSONDecoder()
        self.encoder = {
            let e = JSONEncoder()
            e.outputFormatting = []
            return e
        }()
    }

    // MARK: - Decoded JSON requests

    public func get<T: Decodable & Sendable>(
        _ endpoint: String,
        apiVersion: APIVersion = .v2
    ) async throws -> T {
        let data = try await requestRaw(method: .GET, endpoint: endpoint, body: Data?.none, apiVersion: apiVersion)
        return try decode(data)
    }

    public func post<Out: Decodable & Sendable, In: Encodable & Sendable>(
        _ endpoint: String,
        body: In,
        apiVersion: APIVersion = .v2
    ) async throws -> Out {
        let bodyData = try encodeBody(body)
        let data = try await requestRaw(method: .POST, endpoint: endpoint, body: bodyData, apiVersion: apiVersion)
        return try decode(data)
    }

    public func put<Out: Decodable & Sendable, In: Encodable & Sendable>(
        _ endpoint: String,
        body: In,
        apiVersion: APIVersion = .v2
    ) async throws -> Out {
        let bodyData = try encodeBody(body)
        let data = try await requestRaw(method: .PUT, endpoint: endpoint, body: bodyData, apiVersion: apiVersion)
        return try decode(data)
    }

    public func delete<T: Decodable & Sendable>(
        _ endpoint: String,
        apiVersion: APIVersion = .v2
    ) async throws -> T {
        let data = try await requestRaw(method: .DELETE, endpoint: endpoint, body: Data?.none, apiVersion: apiVersion)
        return try decode(data)
    }

    public func postWithoutBody<T: Decodable & Sendable>(
        _ endpoint: String,
        apiVersion: APIVersion = .v2
    ) async throws -> T {
        let data = try await requestRaw(method: .POST, endpoint: endpoint, body: Data?.none, apiVersion: apiVersion)
        return try decode(data)
    }

    // MARK: - Void responses (server returns empty body or non-JSON)

    public func deleteRaw(_ endpoint: String, apiVersion: APIVersion = .v2) async throws {
        _ = try await requestRaw(method: .DELETE, endpoint: endpoint, body: Data?.none, apiVersion: apiVersion)
    }

    public func postRaw<In: Encodable & Sendable>(
        _ endpoint: String,
        body: In,
        apiVersion: APIVersion = .v2
    ) async throws {
        let bodyData = try encodeBody(body)
        _ = try await requestRaw(method: .POST, endpoint: endpoint, body: bodyData, apiVersion: apiVersion)
    }

    // MARK: - Raw responses

    public func getRawData(_ endpoint: String, apiVersion: APIVersion = .v4) async throws -> Data {
        try await requestRaw(method: .GET, endpoint: endpoint, body: Data?.none, apiVersion: apiVersion)
    }

    public func getRawString(_ endpoint: String, apiVersion: APIVersion = .v2) async throws -> String {
        let data = try await getRawData(endpoint, apiVersion: apiVersion)
        guard let string = String(data: data, encoding: .utf8) else {
            throw CCError.invalidResponse
        }
        return string
    }

    // MARK: - Core request pipeline

    public func requestRaw(
        method: Method,
        endpoint: String,
        body: Data?,
        apiVersion: APIVersion
    ) async throws -> Data {
        guard let url = buildURL(endpoint: endpoint, apiVersion: apiVersion) else {
            throw CCError.invalidURL
        }

        var request = URLRequest(url: url)
        // URLRequest may normalize the URL and append a trailing slash, which
        // breaks the OAuth signature. Re-create with the original path if that
        // happened.
        if let requestPath = request.url?.path,
           requestPath.hasSuffix("/"), !url.path.hasSuffix("/"),
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.path = url.path
            if let fixedURL = components.url {
                request = URLRequest(url: fixedURL)
            }
        }

        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        do {
            request = try signer.signRequest(request)
        } catch {
            throw CCError.authenticationFailed
        }

        if configuration.enableDebugLogging {
            debugLog("🔍 🚀 [CCHTTPClient] \(method.rawValue) \(request.url?.absoluteString ?? "nil")")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw CCError.timeout
        } catch let error as URLError {
            throw CCError.networkError(error)
        } catch {
            throw CCError.unknown(error)
        }

        return try mapResponse(data: data, response: response, method: method, endpoint: endpoint)
    }

    // MARK: - SSE collection (one-shot, with timeout + HEARTBEAT detection)

    // Connects to an SSE endpoint, collects events until a HEARTBEAT arrives
    // after an APPLICATION_LOG burst, or until `timeout` elapses. Used by the
    // logs viewer's initial fetch. For continuous streaming, see Logs service.
    public func getSSEData(
        _ endpoint: String,
        apiVersion: APIVersion = .v4,
        timeout: TimeInterval = 10
    ) async throws -> Data {
        guard let url = buildURL(endpoint: endpoint, apiVersion: apiVersion) else {
            throw CCError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        do {
            request = try signer.signRequest(request)
        } catch {
            throw CCError.authenticationFailed
        }

        if configuration.enableDebugLogging {
            debugLog("🔍 🌊 [CCHTTPClient] SSE GET \(request.url?.absoluteString ?? "?") (timeout \(timeout)s)")
        }

        struct BufferState: Sendable {
            var data = Data()
            var sawLogEvent = false
            var heartbeats = 0
        }
        let buffer = OSAllocatedUnfairLock(initialState: BufferState())
        let session = self.session

        let collectorTask = Task<Void, Error> {
            let (bytes, response) = try await session.bytes(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw CCError.invalidResponse
            }
            guard 200...299 ~= httpResponse.statusCode else {
                throw CCError.httpError(statusCode: httpResponse.statusCode, message: nil)
            }
            for try await line in bytes.lines {
                try Task.checkCancellation()
                let shouldStop = buffer.withLock { state -> Bool in
                    state.data.append(contentsOf: line.utf8)
                    state.data.append(0x0A)
                    if line.contains("APPLICATION_LOG") {
                        state.sawLogEvent = true
                    }
                    if line.contains("HEARTBEAT") {
                        state.heartbeats += 1
                    }
                    // Stop when:
                    //  - we got the historical burst and the server moved on to keep-alive
                    //    (sawLogEvent && a HEARTBEAT arrives), OR
                    //  - we've seen 2 HEARTBEATs without a single APPLICATION_LOG (the app
                    //    simply has no recent logs — don't make the user wait the full
                    //    timeout for an empty result).
                    let burstDone = state.sawLogEvent && line.contains("HEARTBEAT")
                    let emptyStream = !state.sawLogEvent && state.heartbeats >= 2
                    return burstDone || emptyStream
                }
                if shouldStop { return }
            }
        }

        let timeoutTask = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(timeout))
            collectorTask.cancel()
        }
        defer { timeoutTask.cancel() }

        do {
            try await collectorTask.value
        } catch is CancellationError {
            // Timeout fired; return whatever we accumulated.
        }
        return buffer.withLock { $0.data }
    }

    // MARK: - SSE streaming (continuous live tail)

    // Yields raw SSE event blocks (everything between two blank lines) as soon
    // as they arrive. Reconnects with exponential backoff when the connection
    // drops — covers laptop sleep/wake, transient 5xx, and Wi-Fi flapping. The
    // stream ends only when the consumer cancels the iterating Task.
    public func sseEvents(
        _ endpoint: String,
        apiVersion: APIVersion = .v4
    ) -> AsyncThrowingStream<String, Error> {
        let session = self.session
        let signer = self.signer
        let url = buildURL(endpoint: endpoint, apiVersion: apiVersion)
        let debug = configuration.enableDebugLogging

        return AsyncThrowingStream { continuation in
            let task = Task {
                guard let url else {
                    continuation.finish(throwing: CCError.invalidURL)
                    return
                }

                var backoff: Duration = .seconds(1)
                while !Task.isCancelled {
                    do {
                        var request = URLRequest(url: url)
                        request.httpMethod = "GET"
                        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                        request = try signer.signRequest(request)

                        let (bytes, response) = try await session.bytes(for: request)
                        guard let http = response as? HTTPURLResponse else {
                            throw CCError.invalidResponse
                        }
                        guard 200...299 ~= http.statusCode else {
                            throw CCError.httpError(statusCode: http.statusCode, message: nil)
                        }

                        backoff = .seconds(1) // reset after a successful connect
                        var buffer = ""
                        for try await line in bytes.lines {
                            try Task.checkCancellation()
                            if line.isEmpty {
                                if !buffer.isEmpty {
                                    continuation.yield(buffer)
                                    buffer = ""
                                }
                            } else {
                                if !buffer.isEmpty { buffer += "\n" }
                                buffer += line
                            }
                        }
                        // Server closed the stream cleanly — reconnect.
                    } catch is CancellationError {
                        continuation.finish()
                        return
                    } catch {
                        if debug {
                            debugLog("🔄 SSE reconnect after error: \(error.localizedDescription) — backoff \(backoff)")
                        }
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }
                        try? await Task.sleep(for: backoff)
                        backoff = min(backoff * 2, .seconds(30))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Helpers

    private func buildURL(endpoint: String, apiVersion: APIVersion) -> URL? {
        let base = apiVersion == .v2 ? CCConfiguration.apiV2BaseURL : CCConfiguration.apiV4BaseURL
        let clean = endpoint.hasPrefix("/") ? endpoint : "/\(endpoint)"
        var combined = base + clean
        if combined.hasSuffix("/"), !combined.hasSuffix("://") {
            combined.removeLast()
        }
        return URL(string: combined)
    }

    private func encodeBody<T: Encodable>(_ body: T) throws -> Data {
        do {
            return try encoder.encode(body)
        } catch {
            throw CCError.invalidParameters("Failed to encode request body")
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw CCError.parsingError(error)
        }
    }

    private func mapResponse(
        data: Data,
        response: URLResponse,
        method: Method,
        endpoint: String
    ) throws -> Data {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CCError.invalidResponse
        }

        if configuration.enableDebugLogging {
            debugLog("🔍 📡 [CCHTTPClient] \(httpResponse.statusCode) \(method.rawValue) \(endpoint) (\(data.count) bytes)")
        }

        switch httpResponse.statusCode {
        case 200...299: return data
        case 400: throw CCError.invalidParameters(String(data: data, encoding: .utf8) ?? "Bad request")
        case 401: throw CCError.authenticationFailed
        case 403: throw CCError.accessDenied
        case 404: throw CCError.resourceNotFound
        case 409: throw CCError.resourceExists
        case 429: throw CCError.rateLimitExceeded
        case 500...599:
            let msg = String(data: data, encoding: .utf8)
            throw CCError.httpError(statusCode: httpResponse.statusCode, message: msg)
        default:
            let msg = String(data: data, encoding: .utf8)
            throw CCError.httpError(statusCode: httpResponse.statusCode, message: msg)
        }
    }
}
