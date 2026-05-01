import Foundation

/// Service for managing Clever Cloud application metrics and monitoring.
///
/// Implementation notes (carried over from the iOS SDK):
/// - CPU and memory metrics come from the v4 stats API, signed with
///   OAuth 1.0a (same as the official Clever Cloud JS SDK).
/// - Network metrics aren't exposed by v4, so we fall back to Warp10
///   directly for `net_in` / `net_out`.
/// - Period strings (PT1H, P7D, …) are converted to Warp10 spans
///   ("1 h", "7 d", …) on demand.
public nonisolated final class CCApplicationMetricsService: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient
    private let warp10Client: CCWarp10Client

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
        self.warp10Client = CCWarp10Client(httpClient: httpClient)
    }

    // MARK: - Application Metrics

    /// Fetch current app metrics (a snapshot summary). Uses the v4 stats API
    /// directly with OAuth 1.0a — no separate metrics token needed.
    public func getApplicationMetrics(
        applicationId: String,
        organizationId: String,
        period: String = "PT1H"
    ) async throws -> CCApplicationMetrics {
        debugLog("ℹ️ 📊 [CCApplicationMetricsService] Getting metrics for app: \(applicationId)")

        let endpoint = "/stats/organisations/\(organizationId)/resources/\(applicationId)/metrics"
        let queryItems = [
            URLQueryItem(name: "interval", value: "PT5M"),
            URLQueryItem(name: "span", value: period),
        ]
        var components = URLComponents()
        components.queryItems = queryItems
        let queryString = components.query ?? ""
        let fullEndpoint = queryString.isEmpty ? endpoint : "\(endpoint)?\(queryString)"

        let data = try await httpClient.getRawData(fullEndpoint, apiVersion: .v4)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CCError.parsingError(NSError(
                domain: "CCApplicationMetricsService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Invalid metrics response format"]
            ))
        }
        return Self.parseMetricsResponse(json: json, applicationId: applicationId)
    }

    /// Fetch a time series for a single metric type. Network metrics are
    /// served by Warp10, CPU/memory by the v4 stats API.
    public func getApplicationTimeSeries(
        applicationId: String,
        organizationId: String,
        metric: MetricType,
        interval: String = "PT5M",
        span: String = "PT1H",
        totalMemoryMB: Double = 512.0
    ) async throws -> [CCApplicationMetricPoint] {
        debugLog("ℹ️ 📈 [CCApplicationMetricsService] Time series for \(metric.rawValue), app: \(applicationId)")

        // Network metrics: Warp10 is the only source that has them.
        if metric == .networkIn || metric == .networkOut {
            return try await getNetworkMetricsFromWarp10(
                applicationId: applicationId,
                organizationId: organizationId,
                metric: metric,
                span: span
            )
        }

        let endpoint = "/stats/organisations/\(organizationId)/resources/\(applicationId)/metrics"
        let queryItems = [
            URLQueryItem(name: "interval", value: interval),
            URLQueryItem(name: "span", value: span),
            URLQueryItem(name: "only", value: metric.rawValue),
        ]
        var components = URLComponents()
        components.queryItems = queryItems
        let queryString = components.query ?? ""
        let fullEndpoint = queryString.isEmpty ? endpoint : "\(endpoint)?\(queryString)"

        let data = try await httpClient.getRawData(fullEndpoint, apiVersion: .v4)
        return try Self.parseTimeSeriesResponse(data: data, metricType: metric, totalMemoryMB: totalMemoryMB)
    }

    // MARK: - Warp10 Integration

    /// Fetch network metrics from Warp10 directly. Network counters in Warp10
    /// are cumulative bytes, so we compute the per-interval rate by diffing
    /// successive samples. Counter resets (negative diffs caused by an
    /// instance restart) are dropped.
    private func getNetworkMetricsFromWarp10(
        applicationId: String,
        organizationId: String,
        metric: MetricType,
        span: String
    ) async throws -> [CCApplicationMetricPoint] {
        let warp10Span = Self.convertToWarp10Period(span)
        let token = try await warp10Client.getWarp10Token(organizationId: organizationId)
        let metricName = metric == .networkIn ? "net.bytes_recv" : "net.bytes_sent"

        let warpScript = """
        [ '\(token)' '\(metricName)' { 'app_id' '\(applicationId)' } NOW \(warp10Span) ] FETCH
        """

        let data = try await warp10Client.executeWarpScript(warpScript)
        return try Self.parseWarp10NetworkResponse(data: data, metricType: metric)
    }

    // MARK: - Parsing helpers

    static func convertToWarp10Period(_ iso8601Period: String) -> String {
        switch iso8601Period {
        case "PT1H": return "1 h"
        case "PT24H": return "24 h"
        case "P7D": return "7 d"
        case "P30D": return "30 d"
        case "PT5M": return "5 m"
        case "PT15M": return "15 m"
        case "PT30M": return "30 m"
        case "PT6H": return "6 h"
        case "PT12H": return "12 h"
        case "P1D": return "1 d"
        case "P3D": return "3 d"
        case "P14D": return "14 d"
        default: return "1 h"
        }
    }

    /// Parse the Warp10 network response into rate-per-second metric points.
    static func parseWarp10NetworkResponse(
        data: Data,
        metricType: MetricType
    ) throws -> [CCApplicationMetricPoint] {
        guard let outerArray = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            return []
        }

        var points: [CCApplicationMetricPoint] = []

        for element in outerArray {
            guard let gtsArray = element as? [[String: Any]] else { continue }

            for gts in gtsArray {
                guard let _ = gts["c"] as? String,
                      let values = gts["v"] as? [[Any]] else {
                    continue
                }

                let sortedValues = values.sorted { a, b in
                    let tsA = (a[0] as? Double) ?? 0
                    let tsB = (b[0] as? Double) ?? 0
                    return tsA < tsB
                }

                var previousTimestamp: Double?
                var previousValue: Double?

                for valueArray in sortedValues {
                    let timestamp: Double
                    let value: Double

                    if valueArray.count >= 5 {
                        guard let ts = valueArray[0] as? Double,
                              let val = valueArray[4] as? Double else { continue }
                        timestamp = ts
                        value = val
                    } else if valueArray.count >= 2 {
                        guard let ts = valueArray[0] as? Double,
                              let val = valueArray[1] as? Double else { continue }
                        timestamp = ts
                        value = val
                    } else {
                        continue
                    }

                    if let prevTs = previousTimestamp, let prevVal = previousValue {
                        let timeDiffSeconds = (timestamp - prevTs) / 1_000_000
                        let valueDiff = value - prevVal

                        if valueDiff >= 0 && timeDiffSeconds > 0 {
                            let rate = valueDiff / timeDiffSeconds
                            let date = Date(timeIntervalSince1970: timestamp / 1_000_000)
                            points.append(CCApplicationMetricPoint(
                                timestamp: date,
                                value: rate,
                                metricType: metricType.rawValue,
                                unit: metricType.unit
                            ))
                        }
                    }

                    previousTimestamp = timestamp
                    previousValue = value
                }
            }
        }

        points.sort { $0.timestamp < $1.timestamp }
        return points
    }

    /// Parse a v4-stats response into a snapshot CCApplicationMetrics.
    static func parseMetricsResponse(json: [String: Any], applicationId: String) -> CCApplicationMetrics {
        var cpuUsage: Double = 0.0
        var memoryUsage: Double = 0.0
        var networkIn: Int64 = 0
        var networkOut: Int64 = 0

        if let metrics = json["metrics"] as? [[String: Any]] {
            for metric in metrics {
                guard let name = metric["name"] as? String,
                      let values = metric["values"] as? [[Any]],
                      let lastValue = values.last,
                      lastValue.count >= 2,
                      let value = lastValue[1] as? Double else {
                    continue
                }
                switch name {
                case "cpu", "cpu.percent", "cpu_usage":
                    cpuUsage = value
                case "mem", "memory", "mem.available", "memory_usage":
                    memoryUsage = value
                case "net_in", "net.in.bytes", "network_in":
                    networkIn = Int64(value)
                case "net_out", "net.out.bytes", "network_out":
                    networkOut = Int64(value)
                default:
                    break
                }
            }
        }

        // Direct time-series arrays (alternative shape used by some endpoints).
        if let cpuData = json["cpu"] as? [[Any]],
           let lastCpu = cpuData.last, lastCpu.count >= 2,
           let v = lastCpu[1] as? Double {
            cpuUsage = v
        }
        if let memData = json["memory"] as? [[Any]] ?? json["mem"] as? [[Any]],
           let lastMem = memData.last, lastMem.count >= 2,
           let v = lastMem[1] as? Double {
            memoryUsage = v
        }

        return CCApplicationMetrics(
            id: UUID().uuidString,
            applicationId: applicationId,
            timestamp: Date(),
            cpuUsage: cpuUsage,
            memoryUsage: memoryUsage,
            networkIn: networkIn,
            networkOut: networkOut,
            requestCount: 0,
            errorCount: 0,
            responseTime: 0.0,
            activeConnections: 0
        )
    }

    /// Parse a v4-stats time-series response into metric points.
    /// Also handles the special case where the API reports memory as a
    /// percentage that we want to convert into bytes using the flavor's
    /// `totalMemoryMB`.
    static func parseTimeSeriesResponse(
        data: Data,
        metricType: MetricType,
        totalMemoryMB: Double = 512.0
    ) throws -> [CCApplicationMetricPoint] {
        var points: [CCApplicationMetricPoint] = []

        let jsonObject = try JSONSerialization.jsonObject(with: data)
        let metricsArray: [[String: Any]]
        if let array = jsonObject as? [[String: Any]] {
            metricsArray = array
        } else if let dict = jsonObject as? [String: Any] {
            metricsArray = [dict]
        } else {
            return []
        }

        for metric in metricsArray {
            guard let name = metric["name"] as? String else { continue }

            let isMatching: Bool
            switch metricType {
            case .networkIn:
                let lower = name.lowercased()
                isMatching = lower == "net_in" ||
                    lower == "network_in" ||
                    lower == "net.in" ||
                    lower == "net.in.bytes" ||
                    lower == "network.in" ||
                    lower == "network.incoming" ||
                    lower == "net_rx" ||
                    lower == "rx_bytes" ||
                    lower == "network_received" ||
                    (lower.contains("net") && (lower.contains("in") || lower.contains("rx") || lower.contains("recv")))
            case .networkOut:
                let lower = name.lowercased()
                isMatching = lower == "net_out" ||
                    lower == "network_out" ||
                    lower == "net.out" ||
                    lower == "net.out.bytes" ||
                    lower == "network.out" ||
                    lower == "network.outgoing" ||
                    lower == "net_tx" ||
                    lower == "tx_bytes" ||
                    lower == "network_sent" ||
                    (lower.contains("net") && (lower.contains("out") || lower.contains("tx") || lower.contains("send")))
            default:
                isMatching = name == metricType.rawValue
            }

            guard isMatching, let dataArray = metric["data"] as? [[String: Any]] else {
                continue
            }

            for dataPoint in dataArray {
                let timestampMicros: Double
                if let tsDouble = dataPoint["timestamp"] as? Double {
                    timestampMicros = tsDouble
                } else if let tsInt = dataPoint["timestamp"] as? Int {
                    timestampMicros = Double(tsInt)
                } else if let tsString = dataPoint["timestamp"] as? String,
                          let tsParsed = Double(tsString) {
                    timestampMicros = tsParsed
                } else {
                    continue
                }

                let value: Double
                if let numValue = dataPoint["value"] as? Double {
                    value = numValue
                } else if let intValue = dataPoint["value"] as? Int {
                    value = Double(intValue)
                } else if let valueString = dataPoint["value"] as? String,
                          let parsed = Double(valueString) {
                    value = parsed
                } else {
                    continue
                }

                var adjustedValue = value
                if metricType == .memoryUsage && name == "mem" && value <= 100.0 && totalMemoryMB > 0 {
                    adjustedValue = (value / 100.0) * totalMemoryMB * 1024 * 1024
                }

                let pointMetricType = (metricType == .memoryUsage && totalMemoryMB == 0)
                    ? MetricType.cpuUsage.rawValue : metricType.rawValue
                let pointUnit = (metricType == .memoryUsage && totalMemoryMB == 0)
                    ? "%" : metricType.unit

                points.append(CCApplicationMetricPoint(
                    timestamp: Date(timeIntervalSince1970: timestampMicros / 1_000_000),
                    value: adjustedValue,
                    metricType: pointMetricType,
                    unit: pointUnit
                ))
            }
        }

        points.sort { $0.timestamp < $1.timestamp }
        return points
    }
}

// MARK: - Metric Types

/// Available metric types for application monitoring.
public nonisolated enum MetricType: String, Sendable, CaseIterable {
    case cpuUsage = "cpu"
    case memoryUsage = "mem"
    case networkIn = "net_in"
    case networkOut = "net_out"
    case requestCount = "requests"
    case responseTime = "response_time"

    public var displayName: String {
        switch self {
        case .cpuUsage: return "CPU Usage"
        case .memoryUsage: return "Memory Usage"
        case .networkIn: return "Network In"
        case .networkOut: return "Network Out"
        case .requestCount: return "Request Count"
        case .responseTime: return "Response Time"
        }
    }

    public var unit: String {
        switch self {
        case .cpuUsage: return "%"
        case .memoryUsage: return "bytes"
        case .networkIn: return "bytes/s"
        case .networkOut: return "bytes/s"
        case .requestCount: return "requests"
        case .responseTime: return "ms"
        }
    }

    public var color: String {
        switch self {
        case .cpuUsage: return "blue"
        case .memoryUsage: return "green"
        case .networkIn: return "orange"
        case .networkOut: return "red"
        case .requestCount: return "purple"
        case .responseTime: return "yellow"
        }
    }
}

// MARK: - Application Metric Point Model

/// A single data point in an application metrics time series.
public nonisolated struct CCApplicationMetricPoint: Sendable, Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let value: Double
    public let metricType: String
    public let unit: String

    public init(timestamp: Date, value: Double, metricType: String, unit: String) {
        self.id = UUID()
        self.timestamp = timestamp
        self.value = value
        self.metricType = metricType
        self.unit = unit
    }

    /// Formatted value with appropriate unit
    public var formattedValue: String {
        switch metricType {
        case "cpu", "cpu.percent":
            return String(format: "%.1f%%", value)
        case "mem", "memory", "mem.available":
            let mbValue = value / 1024 / 1024
            if mbValue >= 1024 {
                return String(format: "%.1f GB", mbValue / 1024)
            } else if mbValue >= 1 {
                return String(format: "%.0f MB", mbValue)
            } else {
                return String(format: "%.0f KB", value / 1024)
            }
        case "net_in", "net.in.bytes", "network_in":
            return String(format: "%.2f KB/s", value / 1024)
        case "net_out", "net.out.bytes", "network_out":
            return String(format: "%.2f KB/s", value / 1024)
        case "requests", "http.request.count":
            return String(format: "%.0f req", value)
        case "response_time", "http.response.time":
            return String(format: "%.0f ms", value)
        default:
            return String(format: "%.2f %@", value, unit)
        }
    }
}
