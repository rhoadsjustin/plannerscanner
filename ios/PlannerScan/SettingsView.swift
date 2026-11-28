import SwiftUI

struct SettingsView: View {
    static let apiKeyName = "anthropicAPIKey"
    static let defaultModel = "claude-sonnet-5-5"

    @Environment(\.dismiss) private var dismiss
    @AppStorage("model") private var model = SettingsView.defaultModel
    @State private var apiKey = KeychainStore.get(SettingsView.apiKeyName)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-…", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Anthropic API key")
                } footer: {
                    Text("Stored in this device's Keychain. Page photos are sent to the Anthropic API to be read.")
                }

                Section {
                    TextField("Model", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Model")
                } footer: {
                    Text("Any vision-capable model ID from your Anthropic account.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        KeychainStore.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                          for: SettingsView.apiKeyName)
                        if model.trimmingCharacters(in: .whitespaces).isEmpty { model = SettingsView.defaultModel }
                        dismiss()
                    }
                }
            }
        }
    }
}
