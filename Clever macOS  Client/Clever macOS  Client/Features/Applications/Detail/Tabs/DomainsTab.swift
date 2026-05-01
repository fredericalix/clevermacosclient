import SwiftUI

// Domains tab: default Clever Cloud domain + custom vhosts.
// Add/remove flows go through cleverCloudSDK.applications.{addDomain,removeDomain}.
struct DomainsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    @State private var domains: [CCDomain] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var showingAddDomain = false
    @State private var newDomainName = ""
    @State private var isAddingDomain = false

    @State private var domainToDelete: String?
    @State private var showingDeleteConfirmation = false
    @State private var isDeletingDomain = false

    private var cleverAppDomain: String {
        "app-\(application.id).cleverapps.io"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Domains")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button {
                    showingAddDomain = true
                } label: {
                    Label("Add Domain", systemImage: "plus.circle.fill")
                        .font(.subheadline)
                        .fontWeight(.medium)
                }
                .buttonStyle(.borderedProminent)
                .disabled(organizationId == nil)
                .help(organizationId == nil ? "Custom domains require an organization context." : "")
            }
            .padding()

            if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Loading domains...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        defaultDomainSection
                        customDomainsSection
                        dnsHelpSection
                    }
                    .padding()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding()
            }
        }
        .task(id: application.id) {
            await loadDomains()
        }
        .sheet(isPresented: $showingAddDomain) {
            addDomainSheet
        }
        .alert("Remove Domain", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                domainToDelete = nil
            }
            Button("Remove", role: .destructive) {
                if let d = domainToDelete {
                    Task { await removeDomain(d) }
                    domainToDelete = nil
                }
            }
        } message: {
            Text("Are you sure you want to remove '\(domainToDelete ?? "")'? This action cannot be undone.")
        }
    }

    // MARK: - Sections

    private var defaultDomainSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "star.fill").foregroundStyle(.orange)
                Text("Default Domain").font(.headline)
            }
            HStack {
                Image(systemName: "globe")
                    .foregroundStyle(.blue)
                    .font(.title3)
                Text(cleverAppDomain)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                Spacer()
                Button {
                    Pasteboard.copy(cleverAppDomain)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.borderless)
                .help("Copy domain")
            }
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(10)

            Text("This is your default Clever Cloud domain. It cannot be removed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var customDomainsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom Domains").font(.headline)

            if domains.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "link.badge.plus")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No custom domains yet")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Add a custom domain to make your app accessible via your own domain name.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            } else {
                ForEach(domains) { domain in
                    HStack {
                        Image(systemName: "globe")
                            .foregroundStyle(.green)
                            .font(.title3)
                        Text(domain.fqdn)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                        Spacer()
                        Button {
                            Pasteboard.copy(domain.fqdn)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.borderless)
                        .help("Copy domain")

                        Button {
                            domainToDelete = domain.fqdn
                            showingDeleteConfirmation = true
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .disabled(isDeletingDomain || organizationId == nil)
                    }
                    .padding()
                    .background(Color(nsColor: .windowBackgroundColor))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var dnsHelpSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "network").foregroundStyle(.blue)
                Text("Configure your DNS").font(.headline)
            }
            Text("To associate a domain managed by a third-party provider, configure its DNS zone:")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Label("CNAME Record (Recommended)", systemImage: "star.fill")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.orange)
                HStack {
                    Text("domain.par.clever-cloud.com.")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.blue)
                        .textSelection(.enabled)
                    Button {
                        Pasteboard.copy("domain.par.clever-cloud.com.")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(8)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(6)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Label("A Records (For APEX domains)", systemImage: "number")
                    .font(.caption)
                    .fontWeight(.semibold)
                Text("91.208.207.214-218, 220-223")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider()

            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatic HTTPS")
                        .font(.caption2)
                        .fontWeight(.semibold)
                    Text("Let's Encrypt certificates are automatically issued and renewed")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }

    // MARK: - Add domain sheet

    private var addDomainSheet: some View {
        VStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                    Text("Add Custom Domain").font(.headline)
                }
                Text("Enter your domain name without http:// or https://")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Examples: example.com, app.example.com, subdomain.example.org")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 8) {
                Text("Domain Name")
                    .font(.subheadline)
                    .fontWeight(.medium)
                TextField("example.com", text: $newDomainName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            HStack(spacing: 16) {
                Button("Cancel") {
                    newDomainName = ""
                    showingAddDomain = false
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.bordered)

                Button(isAddingDomain ? "Adding..." : "Add Domain") {
                    Task { await addDomain() }
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderedProminent)
                .disabled(newDomainName.isEmpty || isAddingDomain)
            }
        }
        .padding()
        .frame(minWidth: 460, minHeight: 320)
    }

    // MARK: - SDK calls

    private func loadDomains() async {
        guard let orgId = organizationId else {
            domains = []
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let loaded = try await coordinator.cleverCloudSDK.applications.getDomainsForOrganization(
                applicationId: application.id,
                organizationId: orgId
            )
            domains = loaded.filter { !$0.fqdn.contains("cleverapps.io") }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func addDomain() async {
        guard let orgId = organizationId else {
            errorMessage = "Organization ID not available"
            return
        }
        guard isValidDomain(newDomainName) else {
            errorMessage = "Invalid domain format. Please enter a valid domain name."
            return
        }
        isAddingDomain = true
        errorMessage = nil
        defer { isAddingDomain = false }
        do {
            try await coordinator.cleverCloudSDK.applications.addDomain(
                applicationId: application.id,
                organizationId: orgId,
                domain: newDomainName
            )
            newDomainName = ""
            showingAddDomain = false
            await loadDomains()
        } catch {
            errorMessage = "Failed to add domain: \(error.localizedDescription)"
        }
    }

    private func removeDomain(_ domain: String) async {
        guard let orgId = organizationId else {
            errorMessage = "Organization ID not available"
            return
        }
        isDeletingDomain = true
        errorMessage = nil
        defer { isDeletingDomain = false }
        do {
            try await coordinator.cleverCloudSDK.applications.removeDomain(
                applicationId: application.id,
                organizationId: orgId,
                domain: domain
            )
            // Server-side consistency delay; mirrors the iOS double-reload.
            try? await Task.sleep(for: .seconds(2))
            await loadDomains()
        } catch {
            errorMessage = "Failed to remove domain: \(error.localizedDescription)"
        }
    }

    // MARK: - Validation

    private func isValidDomain(_ domain: String) -> Bool {
        let regex = #"^([a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]\.)+[a-zA-Z]{2,}$"#
        let predicate = NSPredicate(format: "SELF MATCHES %@", regex)
        let simpleRegex = #"^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]\.[a-zA-Z]{2,}$"#
        let simplePredicate = NSPredicate(format: "SELF MATCHES %@", simpleRegex)
        return predicate.evaluate(with: domain) || simplePredicate.evaluate(with: domain)
    }
}
