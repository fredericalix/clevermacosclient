import SwiftUI

// Environment variables list with add/edit/delete sheets.
// Reads/writes via cleverCloudSDK.applications (legacy /env endpoint that
// returns the rich CCEnvironmentVariable list, not the flat dictionary).
struct EnvironmentVariablesTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    @State private var variables: [CCEnvironmentVariable] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var showingAddVariable = false
    @State private var newVariableName = ""
    @State private var newVariableValue = ""
    @State private var newIsSecret = false
    @State private var isAdding = false

    @State private var editingVariable: CCEnvironmentVariable?
    @State private var editVariableValue = ""
    @State private var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Environment Variables")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button {
                    showingAddVariable = true
                } label: {
                    Label("Add Variable", systemImage: "plus.circle.fill")
                        .font(.subheadline)
                        .fontWeight(.medium)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()

            if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Loading environment variables...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if variables.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "lock.doc")
                        .font(.system(size: 50))
                        .foregroundStyle(.secondary)
                    Text("No Environment Variables")
                        .font(.title2)
                        .fontWeight(.medium)
                    Text("Add environment variables to configure your application")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Add First Variable") {
                        showingAddVariable = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(variables, id: \.name) { variable in
                            EnvironmentVariableRow(
                                variable: variable,
                                onEdit: { startEditing(variable) },
                                onDelete: { Task { await deleteVariable(variable) } }
                            )
                        }
                    }
                    .padding()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding()
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(8)
                    .padding(.horizontal)
            }
        }
        .task(id: application.id) {
            await loadVariables()
        }
        .sheet(isPresented: $showingAddVariable) {
            addVariableSheet
        }
        .sheet(item: $editingVariable) { variable in
            editVariableSheet(for: variable)
        }
    }

    // MARK: - Sheets

    private var addVariableSheet: some View {
        VStack(spacing: 20) {
            Text("Add Environment Variable")
                .font(.title2)
                .fontWeight(.bold)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Variable Name").font(.headline)
                    TextField("e.g. NODE_ENV", text: $newVariableName)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Variable Value").font(.headline)
                    TextField("e.g. production", text: $newVariableValue)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                }

                Toggle("Mark as Secret", isOn: $newIsSecret)
            }
            .padding(.horizontal)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            HStack(spacing: 16) {
                Button("Cancel") {
                    showingAddVariable = false
                    clearAddForm()
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.bordered)

                Button(isAdding ? "Adding..." : "Add Variable") {
                    Task { await addVariable() }
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderedProminent)
                .disabled(newVariableName.isEmpty || newVariableValue.isEmpty || isAdding)
            }
            .padding()
        }
        .padding()
        .frame(minWidth: 460, minHeight: 360)
    }

    private func editVariableSheet(for variable: CCEnvironmentVariable) -> some View {
        VStack(spacing: 20) {
            Text("Edit Environment Variable")
                .font(.title2)
                .fontWeight(.bold)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Variable Name").font(.headline)
                    Text(variable.name)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Variable Value").font(.headline)
                    TextField("Value", text: $editVariableValue)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                }
            }
            .padding(.horizontal)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            HStack(spacing: 16) {
                Button("Cancel") {
                    editingVariable = nil
                    editVariableValue = ""
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.bordered)

                Button(isSaving ? "Saving..." : "Save") {
                    Task { await saveEditedVariable(originalName: variable.name) }
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderedProminent)
                .disabled(editVariableValue.isEmpty || isSaving)
            }
            .padding()
        }
        .padding()
        .frame(minWidth: 460, minHeight: 360)
    }

    // MARK: - Helpers

    private func startEditing(_ variable: CCEnvironmentVariable) {
        editVariableValue = variable.value
        editingVariable = variable
    }

    private func clearAddForm() {
        newVariableName = ""
        newVariableValue = ""
        newIsSecret = false
    }

    // MARK: - SDK calls

    private func loadVariables() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await coordinator.cleverCloudSDK.applications.getEnvironmentVariables(
                applicationId: application.id,
                organizationId: organizationId
            )
            variables = result.sorted { $0.name < $1.name }
        } catch {
            errorMessage = "Failed to load environment variables: \(error.localizedDescription)"
        }
    }

    private func addVariable() async {
        isAdding = true
        errorMessage = nil
        defer { isAdding = false }
        let variable = CCEnvironmentVariable(
            name: newVariableName,
            value: newVariableValue,
            isSecret: newIsSecret
        )
        do {
            try await coordinator.cleverCloudSDK.applications.setEnvironmentVariable(
                applicationId: application.id,
                variable: variable,
                organizationId: organizationId
            )
            showingAddVariable = false
            clearAddForm()
            await loadVariables()
        } catch {
            errorMessage = "Failed to add variable: \(error.localizedDescription)"
        }
    }

    private func saveEditedVariable(originalName: String) async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        let updated = CCEnvironmentVariable(
            name: originalName,
            value: editVariableValue
        )
        do {
            try await coordinator.cleverCloudSDK.applications.setEnvironmentVariable(
                applicationId: application.id,
                variable: updated,
                organizationId: organizationId
            )
            editingVariable = nil
            editVariableValue = ""
            await loadVariables()
        } catch {
            errorMessage = "Failed to update variable: \(error.localizedDescription)"
        }
    }

    private func deleteVariable(_ variable: CCEnvironmentVariable) async {
        errorMessage = nil
        do {
            try await coordinator.cleverCloudSDK.applications.removeEnvironmentVariable(
                applicationId: application.id,
                name: variable.name,
                organizationId: organizationId
            )
            await loadVariables()
        } catch {
            errorMessage = "Failed to delete variable: \(error.localizedDescription)"
        }
    }
}
