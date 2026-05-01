import SwiftUI
import Charts

// Reusable metrics graph component using SwiftUI Charts (macOS 13+).
// Ported verbatim from iOS, with a light touch on iOS-only color literals.
struct MetricsGraphView: View {
    let title: String
    let dataPoints: [CCApplicationMetricPoint]
    let metricType: MetricType
    let isLoading: Bool
    let period: String
    let rawPeriod: String

    @State private var selectedDataPoint: CCApplicationMetricPoint?

    init(
        title: String,
        dataPoints: [CCApplicationMetricPoint],
        metricType: MetricType,
        isLoading: Bool = false,
        period: String = "Last 24h",
        rawPeriod: String = "PT24H"
    ) {
        self.title = title
        self.dataPoints = dataPoints
        self.metricType = metricType
        self.isLoading = isLoading
        self.period = period
        self.rawPeriod = rawPeriod
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView
            chartContentView
                .frame(height: 200)
            if !dataPoints.isEmpty && !isLoading {
                footerView
            }
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
    }

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(colorForMetric)
                        .frame(width: 8, height: 8)
                    Text(title)
                        .font(.headline)
                        .fontWeight(.semibold)
                }
                Text(period)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let latestPoint = dataPoints.last, !isLoading {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(latestPoint.formattedValue)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(colorForMetric)
                    Text("Current")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var chartContentView: some View {
        if isLoading {
            HStack {
                Spacer()
                VStack(spacing: 8) {
                    ProgressView().scaleEffect(1.2)
                    Text("Loading metrics...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        } else if dataPoints.isEmpty {
            HStack {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No data available")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        } else {
            chartView
        }
    }

    private var chartView: some View {
        Chart(dataPoints, id: \.id) { dataPoint in
            LineMark(
                x: .value("Time", dataPoint.timestamp),
                y: .value("Value", dataPoint.value)
            )
            .foregroundStyle(colorForMetric.gradient)
            .lineStyle(StrokeStyle(lineWidth: 2.5))

            AreaMark(
                x: .value("Time", dataPoint.timestamp),
                y: .value("Value", dataPoint.value)
            )
            .foregroundStyle(colorForMetric.opacity(0.1).gradient)

            if let selectedPoint = selectedDataPoint, selectedPoint.id == dataPoint.id {
                PointMark(
                    x: .value("Time", dataPoint.timestamp),
                    y: .value("Value", dataPoint.value)
                )
                .foregroundStyle(colorForMetric)
                .symbolSize(80)

                RuleMark(x: .value("Time", dataPoint.timestamp))
                    .foregroundStyle(colorForMetric.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                    .annotation(position: .top, alignment: .center) {
                        VStack(alignment: .center, spacing: 2) {
                            Text(dataPoint.formattedValue)
                                .font(.caption)
                                .fontWeight(.semibold)
                            Text(formatTimestamp(dataPoint.timestamp))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(6)
                        .shadow(radius: 2)
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: xAxisStrideComponent, count: xAxisStrideCount)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: xAxisLabelFormat)
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let doubleValue = value.as(Double.self) {
                        Text(formatAxisValue(doubleValue))
                    }
                }
            }
        }
        .chartBackground { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        handleChartTap(at: location, geometry: geometry, proxy: proxy)
                    }
            }
        }
    }

    private var footerView: some View {
        HStack(spacing: 20) {
            StatView(title: "Min", value: formatValue(minValue), color: .secondary)
            StatView(title: "Avg", value: formatValue(averageValue), color: colorForMetric)
            StatView(title: "Max", value: formatValue(maxValue), color: .secondary)
            Spacer()
            trendIndicator
        }
        .padding(.top, 8)
    }

    private struct StatView: View {
        let title: String
        let value: String
        let color: Color
        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.caption).fontWeight(.medium).foregroundStyle(color)
            }
        }
    }

    private var trendIndicator: some View {
        HStack(spacing: 4) {
            Image(systemName: trendIcon)
                .font(.caption)
                .foregroundStyle(trendColor)
            Text(trendText)
                .font(.caption2)
                .foregroundStyle(trendColor)
        }
    }

    // MARK: - Computed properties

    private var xAxisStrideComponent: Calendar.Component {
        switch rawPeriod {
        case "PT1H": return .minute
        case "PT6H": return .hour
        case "PT24H": return .hour
        case "P7D": return .day
        default: return .hour
        }
    }

    private var xAxisStrideCount: Int {
        switch rawPeriod {
        case "PT1H": return 15
        case "PT6H": return 1
        case "PT24H": return 4
        case "P7D": return 1
        default: return 4
        }
    }

    private var xAxisLabelFormat: Date.FormatStyle {
        switch rawPeriod {
        case "PT1H": return .dateTime.hour().minute()
        case "PT6H": return .dateTime.hour(.defaultDigits(amPM: .omitted))
        case "P7D": return .dateTime.weekday(.abbreviated)
        default: return .dateTime.hour(.defaultDigits(amPM: .omitted))
        }
    }

    private var colorForMetric: Color {
        switch metricType {
        case .cpuUsage: return .blue
        case .memoryUsage: return .green
        case .networkIn: return .orange
        case .networkOut: return .red
        case .requestCount: return .purple
        case .responseTime: return .yellow
        }
    }

    private var minValue: Double { dataPoints.map(\.value).min() ?? 0 }
    private var maxValue: Double { dataPoints.map(\.value).max() ?? 0 }
    private var averageValue: Double {
        guard !dataPoints.isEmpty else { return 0 }
        return dataPoints.map(\.value).reduce(0, +) / Double(dataPoints.count)
    }

    private var trendIcon: String {
        guard dataPoints.count >= 2 else { return "minus" }
        let firstHalf = dataPoints.prefix(dataPoints.count / 2).map(\.value).reduce(0, +)
        let secondHalf = dataPoints.suffix(dataPoints.count / 2).map(\.value).reduce(0, +)
        if secondHalf > firstHalf * 1.1 { return "arrow.up" }
        if secondHalf < firstHalf * 0.9 { return "arrow.down" }
        return "minus"
    }

    private var trendColor: Color {
        switch trendIcon {
        case "arrow.up": return metricType == .responseTime ? .red : .green
        case "arrow.down": return metricType == .responseTime ? .green : .red
        default: return .secondary
        }
    }

    private var trendText: String {
        switch trendIcon {
        case "arrow.up": return metricType == .responseTime ? "Slower" : "Rising"
        case "arrow.down": return metricType == .responseTime ? "Faster" : "Falling"
        default: return "Stable"
        }
    }

    // MARK: - Helpers

    private func handleChartTap(at location: CGPoint, geometry: GeometryProxy, proxy: ChartProxy) {
        guard let timestamp = proxy.value(atX: location.x, as: Date.self) else { return }
        let closestPoint = dataPoints.min { p1, p2 in
            abs(p1.timestamp.timeIntervalSince(timestamp)) < abs(p2.timestamp.timeIntervalSince(timestamp))
        }
        selectedDataPoint = closestPoint
        Task {
            try? await Task.sleep(for: .seconds(3))
            if selectedDataPoint?.id == closestPoint?.id {
                selectedDataPoint = nil
            }
        }
    }

    private func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func formatValue(_ value: Double) -> String {
        switch metricType {
        case .cpuUsage:
            return String(format: "%.1f%%", value)
        case .memoryUsage:
            let mbValue = value / 1024 / 1024
            if mbValue >= 1024 { return String(format: "%.1f GB", mbValue / 1024) }
            if mbValue >= 1 { return String(format: "%.0f MB", mbValue) }
            return String(format: "%.0f KB", value / 1024)
        case .networkIn, .networkOut:
            return String(format: "%.1f KB/s", value / 1024)
        case .requestCount:
            return String(format: "%.0f", value)
        case .responseTime:
            return String(format: "%.0f ms", value)
        }
    }

    private func formatAxisValue(_ value: Double) -> String {
        switch metricType {
        case .cpuUsage: return "\(Int(value))%"
        case .memoryUsage:
            let mbValue = value / 1024 / 1024
            if mbValue >= 1024 { return String(format: "%.1fG", mbValue / 1024) }
            if mbValue >= 1 { return "\(Int(mbValue))M" }
            return "\(Int(value / 1024))K"
        case .networkIn, .networkOut: return "\(Int(value / 1024))K"
        case .requestCount: return "\(Int(value))"
        case .responseTime: return "\(Int(value))ms"
        }
    }
}

// MARK: - Metric Value Card

/// Single-value card displaying CPU/memory current value.
struct MetricValueCard: View {
    let title: String
    let dataPoint: CCApplicationMetricPoint?
    let color: Color
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).font(.subheadline).fontWeight(.medium)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else if let point = dataPoint {
                Text(point.formattedValue)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                Text("--")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
    }
}
