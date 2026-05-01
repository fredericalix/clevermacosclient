import SwiftUI

// Add-on metrics tab. Only databases (PostgreSQL, MySQL, Redis) expose
// CPU/memory metrics through the v4 stats API; other providers fall through
// to a "metrics not available" state.
//
// Memory comes back as a percentage for add-ons (no flavor mem to divide
// against), so we pass `totalMemoryMB: 0` to the metrics service which keeps
// the response in percentage form.
struct AddonMetricsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let addon: CCAddon
    let organizationId: String?

    @State private var selectedMetricsPeriod = "PT1H"
    @State private var isLoadingMetrics = false
    @State private var metricsError: String?
    @State private var cpuData: [CCApplicationMetricPoint] = []
    @State private var memData: [CCApplicationMetricPoint] = []

    private var supportsMetrics: Bool {
        let pid = addon.provider.id.lowercased()
        return pid.contains("postgresql") || pid.contains("postgres")
            || pid.contains("mysql")
            || pid.contains("redis")
    }

    var body: some View {
        Group {
            if !supportsMetrics {
                unavailableState
            } else {
                metricsContent
            }
        }
        .task(id: addon.id) {
            if supportsMetrics {
                await loadMetrics()
            }
        }
        .onChange(of: selectedMetricsPeriod) { _, _ in
            if supportsMetrics {
                Task { await loadMetrics() }
            }
        }
    }

    @ViewBuilder
    private var unavailableState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.xyaxis.line")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Metrics not available")
                .font(.headline)
            Text("Metrics are only available for PostgreSQL, MySQL, and Redis add-ons.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    @ViewBuilder
    private var metricsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Performance Metrics")
                        .font(.title2)
                        .fontWeight(.semibold)
                    Spacer()
                    Button {
                        Task { await loadMetrics() }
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
                        dataPoint: cpuData.last,
                        color: .blue,
                        isLoading: isLoadingMetrics
                    )
                    MetricValueCard(
                        title: "Memory",
                        dataPoint: memData.last,
                        color: .green,
                        isLoading: isLoadingMetrics
                    )
                }

                Text("Showing \(formatPeriodDisplay(selectedMetricsPeriod)). Add-on memory is reported as percentage of allocated capacity.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }

    // MARK: - Loading

    private func loadMetrics() async {
        guard let organizationId else {
            metricsError = "Organization context required for metrics."
            return
        }

        let resourceId = addon.realId ?? addon.id

        metricsError = nil
        isLoadingMetrics = true
        defer { isLoadingMetrics = false }

        let metricsList: [MetricType] = [.cpuUsage, .memoryUsage]

        await withTaskGroup(of: (MetricType, Result<[CCApplicationMetricPoint], Error>).self) { group in
            for metric in metricsList {
                group.addTask {
                    do {
                        let points = try await coordinator.cleverCloudSDK.metrics.getApplicationTimeSeries(
                            applicationId: resourceId,
                            organizationId: organizationId,
                            metric: metric,
                            interval: intervalForPeriod(selectedMetricsPeriod),
                            span: selectedMetricsPeriod,
                            // Pass 0 — the metrics service keeps memory as a
                            // percentage when totalMemoryMB is zero, which is
                            // the correct shape for an add-on.
                            totalMemoryMB: 0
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
        case .cpuUsage: cpuData = points
        case .memoryUsage: memData = points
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
