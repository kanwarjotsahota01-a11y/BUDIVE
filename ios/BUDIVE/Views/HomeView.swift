import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var showsSettings = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Group {
                if model.hasKey {
                    VStack(spacing: 0) {
                        Conversation { draft = $0; typing = true }
                        composer
                    }
                } else {
                    KeySetup()
                }
            }
            .background(Color.ink)
            .navigationTitle("BUDIVE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear", systemImage: "trash") { model.clear() }
                        .disabled(model.log.isEmpty || model.isWorking)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView().environment(model).preferredColorScheme(.dark) }
        #if DEBUG
        .onAppear { if model.previewSettings { showsSettings = true } }
        #endif
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let problem = model.voice.problem {
                Text(problem).font(.footnote).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.voice.isListening {
                HStack {
                    Image(systemName: "waveform").symbolEffect(.variableColor.iterative).foregroundStyle(Color.brand)
                    Text(model.voice.transcript.isEmpty ? "Listening…" : model.voice.transcript)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Cancel") { model.voice.stop(send: false) }
                }
                .font(.callout)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask anything", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($typing)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.panel, in: .rect(cornerRadius: 22))
                mainButton
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    @ViewBuilder private var mainButton: some View {
        if model.isWorking {
            RoundButton(icon: "stop.fill", label: "Stop", color: .red) { model.stop() }
        } else if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            RoundButton(icon: "arrow.up", label: "Send", color: .brand) {
                model.send(draft)
                draft = ""
                typing = false
            }
        } else {
            RoundButton(icon: model.voice.isListening ? "checkmark" : "mic.fill",
                        label: model.voice.isListening ? "Finish speaking" : "Speak", color: .brand) {
                if model.voice.isListening { return model.voice.stop(send: true) }
                typing = false
                Task { await model.voice.start(language: model.language) { model.send($0) } }
            }
        }
    }
}

private struct RoundButton: View {
    let icon: String
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(color, in: .circle)
        }
        .accessibilityLabel(label)
    }
}

private struct Conversation: View {
    @Environment(AppModel.self) private var model
    let pick: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if model.log.isEmpty {
                    Welcome(pick: pick).padding(.top, 40)
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(model.log) { EntryRow(entry: $0).id($0.id) }
                        if model.isWorking { ProgressView().padding(.leading, 4) }
                    }
                    .padding()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(model.log.isEmpty ? .top : .bottom)
            .onChange(of: model.log.last?.id) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
            }
        }
    }
}

private struct EntryRow: View {
    let entry: Entry

    var body: some View {
        switch entry.kind {
        case .user:
            Text(entry.text)
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.brand, in: .rect(cornerRadius: 18))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
        case .reply:
            Text(entry.text)
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.panel, in: .rect(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 32)
        case .step:
            Label(entry.text, systemImage: "stop.circle")
                .font(.subheadline).foregroundStyle(Color.brandLight)
        case .error:
            Label(entry.text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline).foregroundStyle(.orange)
        }
    }
}

private struct Welcome: View {
    let pick: (String) -> Void
    private let examples = ["Write a title for my gaming stream", "Explain this like I'm new to it: ", "Translate to Punjabi: "]

    var body: some View {
        VStack(spacing: 18) {
            Image("Logo").resizable().scaledToFit().frame(height: 96).accessibilityHidden(true)
            Text("What do you want to know?").font(.title2.bold())
            VStack(spacing: 10) {
                ForEach(examples, id: \.self) { example in
                    Button { pick(example) } label: {
                        Text(example).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.vertical, 13)
                            .background(Color.panel, in: .rect(cornerRadius: 14))
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

/// First screen: get a free key from Google, paste it, done.
private struct KeySetup: View {
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image("Logo").resizable().scaledToFit().frame(height: 96).accessibilityHidden(true)
                Text("Chat with free Gemini").font(.title2.bold())
                Text("Get a free key from Google, then paste it here. You only do this once.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Link(destination: Gemini.keyPage) {
                    Label("1. Get free key", systemImage: "key.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).controlSize(.large)
                SecureField("2. Paste your key here", text: $key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(Color.panel, in: .rect(cornerRadius: 14))
                Button { start() } label: {
                    Group { if busy { ProgressView() } else { Text("Agree and start") } }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(busy || key.isEmpty)
                if let problem { Text(problem).font(.callout).foregroundStyle(.orange).multilineTextAlignment(.center) }
                Text("Your messages go to Google to get answers. On the free plan, Google may use them to improve its products, so don't send private information. Your key stays on this iPhone.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 40)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func start() {
        busy = true
        problem = nil
        Task {
            do { try await model.saveKey(key); key = "" } catch { problem = error.localizedDescription }
            busy = false
        }
    }
}
