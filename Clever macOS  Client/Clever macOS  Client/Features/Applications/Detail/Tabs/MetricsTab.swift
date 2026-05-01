import SwiftUI

// Metrics tab: time-period segmented picker + CPU/memory cards + Charts-backed
// network in/out graphs. Loads via cleverCloudSDK.metrics on appear and on
// period change. The auto-refresh timer (Phase 6) is a no-op here.
struct MetricsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    @State private var selectedMetricsPeriod = "PT1H"
    @State private var isLoadingMetrics = false
    @State private var pendingMetricsLoads = 0
    @State private var metricsError: String?
    @State private var cpuMetricsData: [CCApplicationMetricPoint] = []
    @State private var memoryMetricsData: [CCApplicationMetricPoint] = []
    @State private var networkInMetricsData: [CCApplicationMetricPoint] = []
    @State private var networkOutMetricsData: [CCApplicationMetricPoint] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                metricsDashboardSection
            }
            .padding()
        }
        .task(id: application.id) {
            await loadMetricsData()
        }
        .onChange(of: selectedMetricsPeriod) { _, _ in
            Task { await loadMetricsData() }
        }
    }

    private var metricsDashboardSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Performance Metrics")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Button {
                    Task { await loadMetricsData() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isLoadingMetrics)
                Picker("Period", selection: $selectedMetricsPeriod) {
                    Text("1H").tag("PT1H")
                    Text("6H").tag("PT6H")
                    Text("24H").tag("PT24H")
                    Text("7D").tag("P7D")
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }

            if let metricsError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(metricsError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            HStack(spacing: 16) {
                MetricValueCard(
                    title: "CPU Usage",
                    dataPoint: cpuMetricsData.last,
                    color: .blue,
                    isLoading: isLoadingMetrics
                )
                MetricValueCard(
                    title: "Memory",
                    dataPoint: memoryMetricsData.last,
                    color: .green,
                    isLoading: isLoadingMetrics
                )
            }

            MetricsGraphView(
                title: "Network In",
                dataPoints: networkInMetricsData,
                metricType: .networkIn,
                isLoading: isLoadingMetrics,
                period: formatPeriodDisplay(selectedMetricsPeriod),
                rawPeriod: selectedMetricsPeriod
            )

            MetricsGraphView(
                title: "Network Out",
                dataPoints: networkOutMetricsData,
                metricType: .networkOut,
                isLoading: isLoadingMetrics,
                period: formatPeriodDisplay(selectedMetricsPeriod),
                rawPeriod: selectedMetricsPeriod
            )
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
    }

    // MARK: - SDK calls

    private func loadMetricsData() async {
        guard let organizationId else {
            metricsError = "Organization context required for metrics."
            return
        }

        metricsError = nil
        isLoadingMetrics = true
        defer { isLoadingMetrics = false }

        let metricsList: [MetricType] = [.cpuUsage, .memoryUsage, .networkIn, .networkOut]
        await withTaskGroup(of: (MetricType, Result<[CCApplicationMetricPoint], Error>).self) { group in
            for metric in metricsList {
                group.addTask {
                    do {
                        let points = try await coordinator.cleverCloudSDK.metrics.getApplicationTimeSeries(
                            applicationId: application.id,
                            organizationId: organizationId,
                            metric: metric,
                            interval: intervalForPeriod(selectedMetricsPeriod),
                            span: selectedMetricsPeriod,
                            totalMemoryMB: Double(application.instance.minFlavor.mem)
                        )
                        return (metric, .success(points))
                    } catch {
                        return (metric, .failure(error))
                    }
                }
            }
            for await (metric, result) in group {
                switch result {
                case .success(let points):
                    apply(points: points, for: metric)
                case .failure(let error):
                    metricsError = "Failed to load \(metric.displayName): \(error.localizedDescription)"
                }
            }
        }
    }

    private func apply(points: [CCApplicationMetricPoint], for metric: MetricType) {
        switch metric {
        case .cpuUsage: cpuMetricsData = points
        case .memoryUsage: memoryMetricsData = points
        case .networkIn: networkInMetricsData = points
        case .networkOut: networkOutMetricsData = points
        default: break
        }
    }

    // MARK: - Period helpers

    private func intervalForPeriod(_ period: String) -> String {
        switch period {
        case "PT1H": return "PT5M"
        case "PT6H": return "PT15M"
        case "PT24H": return "PT1H"
        case "P7D": return "PT6H"
        default: return "PT5M"
        }
    }

    private func formatPeriodDisplay(_ period: String) -> String {
        switch period {
        case "PT1H": return "Last Hour"
        case "PT6H": return "Last 6 Hours"
        case "PT24H": return "Last 24 Hours"
        case "P7D": return "Last 7 Days"
        default: return "Last Hour"
        }
    }
}
