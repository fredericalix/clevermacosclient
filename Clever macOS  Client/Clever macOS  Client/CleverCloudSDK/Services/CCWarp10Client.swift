import Foundation
import os

/// Client for Clever Cloud's Warp10 time-series database.
/// See https://www.clever-cloud.com/developers/doc/metrics/warp10/.
///
/// Warp10 read tokens are obtained via the v2 API and are valid for ~5 days.
/// We cache them per-organization for ~4.5 days to avoid hitting the token
/// endpoint on every metrics query. The cache is guarded by an unfair lock
/// because metrics queries can fan out across concurrent tasks.
public nonisolated final class CCWarp10Client: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient
    private let warp10Endpoint = "https://c2-warp10-clevercloud-customers.services.clever-cloud.com/api/v0"
    private let session: URLSession

    private struct CacheEntry: Sendable {
        let token: String
        let expiry: Date
    }

    private let tokenCache: OSAllocatedUnfairLock<[String: CacheEntry]>

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
        self.tokenCache = OSAllocatedUnfairLock(initialState: [:])
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - Token Management

    /// Get a Warp10 read token for an organization. Tokens are cached for
    /// ~4.5 days (slightly under the upstream 5-day expiry, to avoid using
    /// a token that would expire mid-flight).
    public func getWarp10Token(organizationId: String) async throws -> String {
        if let cached = tokenCache.withLock({ $0[organizationId] }), cached.expiry > Date() {
            debugLog("ℹ️ 🎫 [CCWarp10Client] Using cached token for org: \(organizationId)")
            return cached.token
        }

        debugLog("ℹ️ 🎫 [CCWarp10Client] Fetching new Warp10 token for org: \(organizationId)")
        let raw = try await httpClient.getRawString("/metrics/read/\(organizationId)", apiVersion: .v2)
        let cleanToken = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let expiry = Date().addingTimeInterval(4.5 * 24 * 60 * 60)

        tokenCache.withLock { cache in
            cache[organizationId] = CacheEntry(token: cleanToken, expiry: expiry)
        }
        debugLog("ℹ️ ✅ [CCWarp10Client] Cached new Warp10 token for org: \(organizationId) (\(cleanToken.prefix(8))...)")
        return cleanToken
    }

    // MARK: - WarpScript Execution

    /// Execute a WarpScript query against the Warp10 endpoint.
    /// Returns the raw response data.
    public func executeWarpScript(_ script: String) async throws -> Data {
        debugLog("ℹ️ 📝 [CCWarp10Client] Executing WarpScript (\(script.count) chars)")

        guard let url = URL(string: "\(warp10Endpoint)/exec") else {
            throw CCError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/text", forHTTPHeaderField: "Content-Type")
        request.httpBody = script.data(using: .utf8)

        do {
            let (data, _) = try await session.data(for: request)
            debugLog("ℹ️ ✅ [CCWarp10Client] WarpScript OK, \(data.count) bytes")
            return data
        } catch let error as URLError where error.code == .timedOut {
            throw CCError.timeout
        } catch let error as URLError {
            throw CCError.networkError(error)
        } catch {
            throw CCError.unknown(error)
        }
    }

    // MARK: - Application Metrics Queries

    /// Get CPU usage metrics for an application using WarpScript.
    public func getCPUMetrics(
        applicationId: String,
        organizationId: String,
        span: String = "1 h"
    ) async throws -> [CCApplicationMetricPoint] {
        let token = try await getWarp10Token(organizationId: organizationId)
        let script = createCPUWarpScript(token: token, applicationId: applicationId, span: span)
        let data = try await executeWarpScript(script)
        return try parseWarp10Response(data: data, metricType: .cpuUsage)
    }

    /// Get memory usage metrics for an application using WarpScript.
    public func getMemoryMetrics(
        applicationId: String,
        organizationId: String,
        span: String = "1 h"
    ) async throws -> [CCApplicationMetricPoint] {
        let token = try await getWarp10Token(organizationId: organizationId)
        let script = createMemoryWarpScript(token: token, applicationId: applicationId, span: span)
        let data = try await executeWarpScript(script)
        return try parseWarp10Response(data: data, metricType: .memoryUsage)
    }

    /// Get network I/O metrics for an application using WarpScript.
    /// Returns both `net.in.bytes` and `net.out.bytes` series.
    public func getNetworkMetrics(
        applicationId: String,
        organizationId: String,
        span: String = "1 h"
    ) async throws -> [CCApplicationMetricPoint] {
        let token = try await getWarp10Token(organizationId: organizationId)
        let script = createNetworkWarpScript(token: token, applicationId: applicationId, span: span)
        let data = try await executeWarpScript(script)
        return try parseWarp10NetworkResponse(data: data)
    }

    // MARK: - WarpScript Generation

    private func createCPUWarpScript(token: String, applicationId: String, span: String) -> String {
        return """
        [ '\(token)' 'cpu.usage_user' { 'app_id' '\(applicationId)' } NOW \(span) ] FETCH
        """
    }

    private func createMemoryWarpScript(token: String, applicationId: String, span: String) -> String {
        return """
        [ '\(token)' 'mem.used_percent' { 'app_id' '\(applicationId)' } NOW \(span) ] FETCH
        """
    }

    private func createNetworkWarpScript(token: String, applicationId: String, span: String) -> String {
        return """
        [ '\(token)' 'net.bytes_recv' { 'app_id' '\(applicationId)' } NOW \(span) ] FETCH
        [ '\(token)' 'net.bytes_sent' { 'app_id' '\(applicationId)' } NOW \(span) ] FETCH
        """
    }

    // MARK: - Response Parsing

    /// Parse a Warp10 GeoTime Series response into metric points.
    private func parseWarp10Response(
        data: Data,
        metricType: MetricType
    ) throws -> [CCApplicationMetricPoint] {
        guard let outerArray = try JSONSerialization.jsonObject(with: data) as? [Any],
              let gtsArray = outerArray.first as? [Any] else {
            throw CCError.parsingError(NSError(
                domain: "CCWarp10Client",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Invalid Warp10 response format"]
            ))
        }

        var points: [CCApplicationMetricPoint] = []

        for gtsElement in gtsArray {
            guard let gts = gtsElement as? [String: Any],
                  let _ = gts["c"] as? String,
                  let values = gts["v"] as? [[Any]] else {
                continue
            }

            for valueArray in values {
                guard valueArray.count >= 2,
                      let timestamp = valueArray[0] as? Double,
                      let value = valueArray[1] as? Double else {
                    continue
                }
                let date = Date(timeIntervalSince1970: timestamp / 1_000_000)
                points.append(CCApplicationMetricPoint(
                    timestamp: date,
                    value: value,
                    metricType: metricType.rawValue,
                    unit: metricType.unit
                ))
            }
        }
        points.sort { $0.timestamp < $1.timestamp }
        return points
    }

    /// Parse a network metrics response (handles both in and out series).
    private func parseWarp10NetworkResponse(data: Data) throws -> [CCApplicationMetricPoint] {
        guard let outerArray = try JSONSerialization.jsonObject(with: data) as? [Any],
              let gtsArray = outerArray.first as? [Any] else {
            throw CCError.parsingError(NSError(
                domain: "CCWarp10Client",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Invalid Warp10 network response format"]
            ))
        }

        var points: [CCApplicationMetricPoint] = []

        for gtsElement in gtsArray {
            guard let gts = gtsElement as? [String: Any],
                  let className = gts["c"] as? String,
                  let values = gts["v"] as? [[Any]] else {
                continue
            }

            let metricType: String
            let unit: String
            if className.contains("recv") {
                metricType = "net.in.bytes"
                unit = "bytes/s"
            } else if className.contains("sent") {
                metricType = "net.out.bytes"
                unit = "bytes/s"
            } else {
                continue
            }

            for valueArray in values {
                guard valueArray.count >= 2,
                      let timestamp = valueArray[0] as? Double,
                      let value = valueArray[1] as? Double else {
                    continue
                }
                let date = Date(timeIntervalSince1970: timestamp / 1_000_000)
                points.append(CCApplicationMetricPoint(
                    timestamp: date,
                    value: value,
                    metricType: metricType,
                    unit: unit
                ))
            }
        }
        points.sort { $0.timestamp < $1.timestamp }
        return points
    }
}

// MARK: - Supporting Models

/// Response model for the Warp10 token API
public nonisolated struct CCWarp10TokenResponse: Codable, Sendable {
    public let token: String

    public init(token: String) {
        self.token = token
    }
}
