import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if model.hasKey { GeminiSection() }
                Section("Voice") {
                    Picker("I speak", selection: $model.language) {
                        Text("Same as iPhone").tag("")
                        ForEach(VoiceInput.languages, id: \.identifier) { Text(VoiceInput.name($0)).tag($0.identifier) }
                    }
                    Toggle("Read answers aloud", isOn: $model.speaksReplies)
                }
                Section {
                    LabeledContent("Version", value: Self.version)
                    Link("BUDIVE on GitHub", destination: URL(string: "https://github.com/kanwarjotsahota01-a11y/BUDIVE")!)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ink)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(.brand)
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }
}

private struct GeminiSection: View {
    @Environment(AppModel.self) private var model
    @State private var problem: String?

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Model", selection: $model.chosenModel) {
                Text("Automatic").tag("")
                ForEach(model.models, id: \.self) { Text($0).tag($0) }
                if !model.chosenModel.isEmpty, !model.models.contains(model.chosenModel) {
                    Text(model.chosenModel).tag(model.chosenModel)
                }
            }
            Button("Remove key", role: .destructive) { model.removeKey() }
            if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
        } header: { Text("Google Gemini") } footer: {
            Text("Only models with a free plan are listed. It stays free as long as billing is off for your key in Google AI Studio. Your key stays on this iPhone.")
        }
        .task {
            do { try await model.loadModels() } catch { if !Task.isCancelled { problem = error.localizedDescription } }
        }
    }
}
