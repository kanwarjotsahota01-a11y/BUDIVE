import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var showsSettings = false
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Mode", selection: $model.mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(model.voice.isListening)
                .padding(.horizontal)
                .padding(.vertical, 8)
                Conversation(pick: { draft = $0; typing = true }, openSettings: { showsSettings = true })
                if model.mode == .pc, model.pc != nil { QuickActions() }
                composer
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
                TextField(model.mode == .pc ? "Tell your PC what to do" : "Ask anything", text: $draft, axis: .vertical)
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
    let openSettings: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if model.log.isEmpty {
                    Welcome(pick: pick, openSettings: openSettings).padding(.top, 40)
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
            Label(entry.text, systemImage: "cursorarrow.rays")
                .font(.subheadline).foregroundStyle(Color.brandLight)
        case .error:
            Label(entry.text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline).foregroundStyle(.orange)
        }
    }
}

private struct Welcome: View {
    @Environment(AppModel.self) private var model
    let pick: (String) -> Void
    let openSettings: () -> Void

    private var examples: [String] {
        model.mode == .pc
            ? ["YouTube kholo", "Open Calculator", "Search Punjabi songs on YouTube", "What's on my screen?"]
            : ["Write a title for my gaming stream", "Explain this like I'm new to it: ", "Translate to Punjabi: "]
    }

    var body: some View {
        VStack(spacing: 18) {
            Image("Logo").resizable().scaledToFit().frame(height: 96).accessibilityHidden(true)
            if model.mode == .pc, model.pc == nil {
                Text("Connect your PC").font(.title2.bold())
                Text("Run BUDIVE-Phone.bat on your PC, then enter the address and code it shows.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Connect", action: openSettings).buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Text(model.mode == .pc ? "What should your PC do?" : "What do you want to know?").font(.title2.bold())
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
        }
        .padding(.horizontal, 24)
    }
}

private struct QuickActions: View {
    @Environment(AppModel.self) private var model

    private let actions: [(icon: String, action: PCAction)] = [
        ("playpause.fill", PCAction("hotkey", ["keys": "playpause"], label: "Play / pause")),
        ("speaker.minus.fill", PCAction("hotkey", ["keys": "volume_down"], label: "Volume down")),
        ("speaker.plus.fill", PCAction("hotkey", ["keys": "volume_up"], label: "Volume up")),
        ("arrow.up", PCAction("scroll", ["direction": "up", "amount": 5], label: "Scroll up")),
        ("arrow.down", PCAction("scroll", ["direction": "down", "amount": 5], label: "Scroll down")),
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(actions, id: \.icon) { item in
                Button { model.perform(item.action) } label: {
                    Image(systemName: item.icon).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.panel, in: .rect(cornerRadius: 12))
                }
                .accessibilityLabel(item.action.label)
                .disabled(model.isWorking)
            }
            Button { model.stop() } label: {
                Image(systemName: "hand.raised.fill").frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.red.opacity(0.22), in: .rect(cornerRadius: 12)).foregroundStyle(.red)
            }
            .accessibilityLabel("Stop everything on the PC")
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
}
