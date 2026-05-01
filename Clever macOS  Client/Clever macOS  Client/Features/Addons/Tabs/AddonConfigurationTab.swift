import SwiftUI

// Add-on configuration tab. Shows:
//   - plan details (current plan, price, features) with a Change Plan button
//     when the full provider record is available and lists alternative plans
//   - add-on metadata (id, real id, created date, description)
//   - danger zone (destroy add-on, name-confirmation)
//
// Plan changes call CCAddonService.changeAddonPlan and refresh the addon
// binding on success. Destroy calls deleteAddon and notifies the parent so
// the row gets removed from the list and the detail falls back to the empty
// state.
struct AddonConfigurationTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    @Binding var addon: CCAddon
    let fullProvider: CCAddonProvider?
    let organizationId: String?
    let onAddonDestroyed: (String) -> Void

    @State private var configurationMessage: String?

    // Plan picker
    @State private var showingPlanPicker = false
    @State private var pendingPlanId: String?
    @State private var isChangingPlan = false

    // Destroy
    @State private var showingDestroyConfirmation = false
    @State private var isDestroying = false
    @State private var destroyConfirmationText = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Configuration")
                    .font(.title2)
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                planSection
                infoSection
                dangerZoneSection

                if let configurationMessage {
                    Text(configurationMessage)
                        .font(.caption)
                        .foregroundStyle(.blue)
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(8)
                        .padding(.horizontal)
                }
            }
            .padding(.top, 16)
        }
        .sheet(isPresented: $showingPlanPicker) {
            planPickerSheet
        }
    }

    // MARK: - Plan section

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Plan Details").font(.headline)
                Spacer()
                if isChangingPlan {
                    ProgressView().scaleEffect(0.8)
                }
            }
            HStack {
                Text("Current Plan:")
                Spacer()
                Text(addon.plan.name).fontWeight(.medium)
            }
            HStack {
                Text("Price:")
                Spacer()
                Text(formatPrice(addon.plan.price)).fontWeight(.medium)
            }

            if let features = addon.plan.features, !features.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Features:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(features) { feature in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.caption)
                            Text(feature.name)
                                .font(.subheadline)
                            if let value = feature.value {
                                Spacer()
                                Text(value)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }

            if let provider = fullProvider, let plans = provider.plans, plans.count > 1 {
                Button {
                    showingPlanPicker = true
                } label: {
                    HStack {
                        Image(systemName: "arrow.triangle.swap")
                        Text("Change Plan")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isChangingPlan)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    // MARK: - Info section

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add-on Information").font(.headline)

            if let description = addon.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("Add-on ID:")
                Spacer()
                Text(addon.id)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Button {
                    Pasteboard.copy(addon.id)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Copy ID")
            }

            if let realId = addon.realId {
                HStack {
                    Text("Real ID:")
                    Spacer()
                    Text(realId)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Button {
                        Pasteboard.copy(realId)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Copy Real ID")
                }
            }

            if let createdAt = addon.createdAt {
                HStack {
                    Text("Created:")
                    Spacer()
                    Text(createdAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Text("Region:")
                Spacer()
                Text(addon.region.uppercased())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    // MARK: - Danger zone

    private var dangerZoneSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("⚠️ Danger Zone")
                .font(.headline)
                .foregroundStyle(.red)
            Text("Permanently delete this add-on and all its data. This action cannot be undone.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                showingDestroyConfirmation = true
            } label: {
                HStack {
                    Image(systemName: "trash.fill")
                    Text(isDestroying ? "Destroying..." : "Destroy Add-on")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(isDestroying)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.red.opacity(0.1))
        .cornerRadius(12)
        .padding(.horizontal)
        .alert("Destroy Add-on", isPresented: $showingDestroyConfirmation) {
            TextField("Type add-on name to confirm", text: $destroyConfirmationText)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) { destroyConfirmationText = "" }
            Button("Destroy", role: .destructive) {
                Task { await destroyAddon() }
            }
            .disabled(destroyConfirmationText != addon.name)
        } message: {
            Text("This will permanently delete '\(addon.name)' and all its data.\n\nType the add-on name '\(addon.name)' to confirm.")
        }
    }

    // MARK: - Plan picker sheet

    @ViewBuilder
    private var planPickerSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Change Plan")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button("Cancel") { showingPlanPicker = false }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            if let plans = fullProvider?.plansForRegion(addon.region), !plans.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(plans) { plan in
                            Button {
                                pendingPlanId = plan.id
                                Task { await applyPlanChange(plan) }
                            } label: {
                                planRow(plan: plan)
                            }
                            .buttonStyle(.plain)
                            .disabled(plan.id == addon.plan.id || isChangingPlan)
                        }
                    }
                    .padding()
                }
            } else {
                Text("No alternative plans available.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .frame(minWidth: 480, minHeight: 400)
    }

    @ViewBuilder
    private func planRow(plan: CCAddonPlan) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(plan.name)
                        .font(.headline)
                    if plan.id == addon.plan.id {
                        Text("CURRENT")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.2))
                            .foregroundStyle(.green)
                            .cornerRadius(4)
                    }
                }
                if let features = plan.features, !features.isEmpty {
                    let summary = features.prefix(3).map { f in
                        if let v = f.value { return "\(f.name): \(v)" }
                        return f.name
                    }.joined(separator: " · ")
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(formatPrice(plan.price))
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(plan.id == addon.plan.id ? Color.secondary : Color.green)
            if pendingPlanId == plan.id && isChangingPlan {
                ProgressView().scaleEffect(0.8)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
    }

    // MARK: - Actions

    private func applyPlanChange(_ plan: CCAddonPlan) async {
        guard plan.id != addon.plan.id else { return }
        isChangingPlan = true
        configurationMessage = "Changing plan to '\(plan.name)'..."
        defer {
            isChangingPlan = false
            pendingPlanId = nil
        }
        do {
            try await coordinator.cleverCloudSDK.addons.changeAddonPlan(
                addonId: addon.id,
                newPlanId: plan.id,
                organizationId: organizationId
            )
            // Refresh the add-on so the new plan shows up.
            let updated = try await coordinator.cleverCloudSDK.addons.getAddon(
                addonId: addon.id,
                organizationId: organizationId
            )
            addon = updated
            configurationMessage = "✅ Plan changed to '\(plan.name)'"
            showingPlanPicker = false
            try? await Task.sleep(for: .seconds(3))
            configurationMessage = nil
        } catch {
            configurationMessage = "❌ Failed to change plan: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    private func destroyAddon() async {
        guard destroyConfirmationText == addon.name else { return }
        isDestroying = true
        configurationMessage = "🗑️ Destroying add-on '\(addon.name)'..."
        let destroyedId = addon.id
        defer {
            isDestroying = false
            destroyConfirmationText = ""
        }
        do {
            try await coordinator.cleverCloudSDK.addons.deleteAddon(
                addonId: addon.id,
                organizationId: organizationId
            )
            configurationMessage = "✅ Add-on destroyed"
            onAddonDestroyed(destroyedId)
        } catch {
            configurationMessage = "❌ Failed to destroy add-on: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    // MARK: - Helpers

    private func formatPrice(_ price: Double) -> String {
        if price == 0 { return "Free" }
        return String(format: "€%.2f/mo", price)
    }
}
