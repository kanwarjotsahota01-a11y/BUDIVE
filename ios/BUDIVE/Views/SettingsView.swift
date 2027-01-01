import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                PCSection()
                AISection().id(model.provider)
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

private struct PCSection: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var code = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        Section {
            if let pc = model.pc {
                LabeledContent("Connected to", value: pc.host)
                Button("Disconnect", role: .destructive) { model.forgetPC() }
            } else {
                TextField("PC address, like 192.168.1.20", text: $address)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Pairing code", text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().monospaced()
                Button { connect() } label: {
                    HStack { Text("Connect"); if busy { Spacer(); ProgressView() } }
                }
                .disabled(busy || address.isEmpty || code.isEmpty)
                if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
            }
        } header: { Text("My PC") } footer: {
            Text(model.pc == nil
                 ? "Run BUDIVE-Phone.bat on your PC to see both. Use this only on Wi-Fi you trust: the link isn't encrypted unless you use Tailscale."
                 : "Before BUDIVE sends, buys or deletes something, it asks for approval on the PC screen.")
        }
    }

    private func connect() {
        busy = true
        problem = nil
        Task {
            do { try await model.connect(address: address, code: code); code = "" }
            catch { problem = error.localizedDescription }
            busy = false
        }
    }
}

private struct AISection: View {
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var models: [String] = []
    @State private var busy = false
    @State private var problem: String?
    @State private var asksConsent = false

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("AI", selection: $model.provider) { ForEach(AIProvider.allCases) { Text($0.title).tag($0) } }
            if model.provider == .apple {
                if let why = AppleModel.problem {
                    Text(why).font(.footnote).foregroundStyle(.orange)
                } else {
                    Label("Ready on this iPhone", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            } else if model.apiKey.isEmpty {
                SecureField("Paste your API key", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Save key") { asksConsent = true }.disabled(key.isEmpty)
                if let page = model.provider.keyPage { Link("Get a key", destination: page) }
            } else {
                if !models.isEmpty || !model.model.isEmpty {
                    Picker("Model", selection: Binding(get: { model.model }, set: { model.chooseModel($0) })) {
                        if model.model.isEmpty { Text("Choose").tag("") }
                        ForEach(choices, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
                if busy { ProgressView() }
                Button("Remove key", role: .destructive) { _ = model.saveKey(""); models = [] }
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
        } header: { Text("AI") } footer: { Text(footer) }
        .task(id: model.apiKey) { await loadModels() }
        .alert("Send data to \(model.provider.company)?", isPresented: $asksConsent) {
            Button("Cancel", role: .cancel) {}
            Button("Agree and save") {
                if model.saveKey(key) { key = "" } else { problem = "iOS couldn't save the key. Try again." }
            }
        } message: {
            Text("Your messages go to \(model.provider.company) to get answers. For PC tasks, the text on your PC screen is sent too.")
        }
    }

    private var choices: [String] {
        model.model.isEmpty || models.contains(model.model) ? models : [model.model] + models
    }

    private var footer: String {
        model.provider == .apple
            ? "Free, private and works offline. Simple PC commands like “YouTube kholo” work without any AI."
            : "Your key stays in this iPhone's Keychain. \(model.provider.company) may charge your account for use."
    }

    private func loadModels() async {
        guard model.provider.needsKey, !model.apiKey.isEmpty else { return }
        busy = true
        problem = nil
        do {
            models = try await CloudModel.models(provider: model.provider, key: model.apiKey)
        } catch {
            if !Task.isCancelled { problem = error.localizedDescription }
        }
        busy = false
    }
}
