import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let exe = UTType(filenameExtension: "exe") ?? .data
}

struct ContentView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: store.chooseExecutable) {
                    Label("Add Windows App", systemImage: "plus")
                }
                .help("Add Windows App")
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil, perform: handleDrop)
        .onOpenURL { store.openExecutable($0) }
        .alert("Vintide", isPresented: noticeIsPresented) {
            Button("OK") { store.notice = nil }
        } message: {
            Text(store.notice ?? "")
        }
        .alert("Rosetta is required", isPresented: $store.needsRosettaConfirmation) {
            Button("Install Rosetta") { store.installRosetta() }
            Button("Cancel", role: .cancel) { store.cancelRosettaInstallation() }
        } message: {
            Text("Apple's Rosetta component lets the Wine engine run on this Mac. macOS installs it once for all compatible apps.")
        }
        .alert("Update available", isPresented: $store.isUpdateAvailable) {
            Button("Open Release") { store.openUpdate() }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Vintide \(store.update?.version ?? "") is ready to download.")
        }
    }

    private var sidebar: some View {
        List(store.apps, selection: $store.selectedID) { app in
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                    Text(store.runStates[app.id]?.label ?? "Ready")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "app.window")
                    .foregroundStyle(store.runStates[app.id] == .running ? .red : .secondary)
            }
            .tag(app.id)
            .contextMenu {
                Button("Show in Finder") { store.revealExecutable(app) }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Windows Apps")
        .safeAreaInset(edge: .bottom) {
            EngineStatusRow(store: store)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let app = store.selectedApp {
            AppDetailView(store: store, app: app)
                .id(app.id)
        } else {
            EmptyLibraryView(store: store)
        }
    }

    private var noticeIsPresented: Binding<Bool> {
        Binding(
            get: { store.notice != nil },
            set: { if !$0 { store.notice = nil } }
        )
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let url else { return }
            Task { @MainActor in store.openExecutable(url) }
        }
        return true
    }
}

private struct EmptyLibraryView: View {
    @ObservedObject var store: AppStore
    @State private var nearbyExecutables: [URL] = []

    var body: some View {
        ContentUnavailableView {
            Label("No Windows apps", systemImage: "macwindow.badge.plus")
        } description: {
            Text(description)
        } actions: {
            VStack(spacing: 10) {
                Button("Choose a Windows .exe…", action: store.chooseExecutable)
                    .buttonStyle(.borderedProminent)

                if !nearbyExecutables.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Found on your Mac")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(nearbyExecutables, id: \.self) { url in
                            Button(url.lastPathComponent) {
                                store.openExecutable(url)
                            }
                            .buttonStyle(.link)
                        }
                    }
                }
            }
        }
        .task {
            nearbyExecutables = await Task.detached(priority: .utility) {
                ExecutableFinder.nearbyExecutables()
            }.value
        }
    }

    private var description: String {
        "Choose a Windows .exe, or open one Vintide found in Downloads or on your Desktop. Vintide downloads Wine automatically the first time you open an app."
    }
}

private struct EngineStatusRow: View {
    @ObservedObject var store: AppStore

    var body: some View {
        HStack(spacing: 7) {
            if store.engineInstallState.isBusy || store.isInstallingRosetta {
                if case .downloading(let progress) = store.engineInstallState {
                    ProgressView(value: progress)
                } else {
                    ProgressView()
                }
            } else {
                Circle()
                    .fill(store.engine == nil ? Color.secondary : Color.green)
                    .frame(width: 7, height: 7)
            }
            Text(engineStatusLabel)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.bar)
    }

    private var engineStatusLabel: String {
        if store.isInstallingRosetta { return "Installing…" }
        switch store.engineInstallState {
        case .downloading(let progress): return "Downloading \(Int(progress * 100))%"
        case .installing: return "Setting up…"
        default: return store.engine == nil ? "Wine needed" : "Wine ready"
        }
    }
}

private struct AppDetailView: View {
    @ObservedObject var store: AppStore
    @State private var draft: WindowsApp
    @State private var showingRemoveConfirmation = false

    init(store: AppStore, app: WindowsApp) {
        self.store = store
        _draft = State(initialValue: app)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: "app.window")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(.secondary)
                    .frame(width: 48)

                VStack(alignment: .leading, spacing: 3) {
                    TextField("App name", text: $draft.name)
                        .textFieldStyle(.plain)
                        .font(.title2.weight(.semibold))
                        .onSubmit(save)
                    Text(draft.executableURL.lastPathComponent)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    save()
                    store.makeMacApp(draft)
                } label: {
                    Label("Make Mac App", systemImage: "macwindow.badge.plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    save()
                    store.launch(draft)
                } label: {
                    Label(runButtonTitle, systemImage: "play.fill")
                        .frame(minWidth: 78)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isLaunching || store.engineInstallState.isBusy || store.isInstallingRosetta)
            }
            .padding(24)

            Divider()

            if store.engineInstallState.isBusy {
                HStack(spacing: 10) {
                    if case .downloading(let progress) = store.engineInstallState {
                        ProgressView(value: progress)
                            .frame(width: 72)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(store.engineInstallState.label)
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 11)
                .background(Color.secondary.opacity(0.06))

                Divider()
            }

            Form {
                LabeledContent("File") {
                    HStack {
                        Text(draft.executablePath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Button("Show") { store.revealExecutable(draft) }
                    }
                }

                LabeledContent("Arguments") {
                    TextField("Optional", text: $draft.arguments)
                        .onSubmit(save)
                }

                LabeledContent("Status") {
                    Text(store.runStates[draft.id]?.label ?? "Ready")
                        .foregroundStyle(statusColor)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Spacer()

            Divider()

            HStack {
                Button("Remove App…", role: .destructive) {
                    showingRemoveConfirmation = true
                }
                Spacer()
                Text("Each app gets its own Windows files and settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .confirmationDialog(
            "Remove \(draft.name)?",
            isPresented: $showingRemoveConfirmation
        ) {
            Button("Remove App and Windows Data", role: .destructive) {
                store.remove(draft, deletePrefix: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The original .exe will stay where it is.")
        }
        .onDisappear(perform: save)
    }

    private var isLaunching: Bool {
        let state = store.runStates[draft.id]
        return state == .starting || state == .running || store.engineInstallState.isBusy || store.isInstallingRosetta
    }

    private var runButtonTitle: String {
        switch store.runStates[draft.id] {
        case .starting: "Starting"
        case .running: "Running"
        default: store.engineInstallState.isBusy ? "Preparing" : "Open"
        }
    }

    private var statusColor: Color {
        if case .failed = store.runStates[draft.id] { return .red }
        return .secondary
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.name.isEmpty {
            draft.name = WindowsApp.suggestedName(for: draft.executableURL)
        }
        store.update(draft)
    }
}

struct EngineSettingsView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        Form {
            Section("Updates") {
                HStack {
                    Text(store.update == nil ? "Version \(currentVersion)" : "Version \(store.update?.version ?? currentVersion) available")
                    Spacer()
                    if store.isCheckingForUpdate {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button("Check Now") { store.checkForUpdates() }
                    }
                }
            }

            LabeledContent("Wine") {
                VStack(alignment: .trailing, spacing: 8) {
                    Text(store.engineDescription)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .foregroundStyle(store.engine == nil ? .orange : .secondary)
                        .textSelection(.enabled)
                    HStack {
                        Button("Check Again") { store.refreshEngine() }
                        Button("Choose…") { store.chooseEngine() }
                    }
                }
            }

            Text(store.engine == nil
                 ? "Choose the wine or wine64 executable from your Wine installation."
                 : "Vintide found Wine. You only need to change this if an app requires another build.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1"
    }
}
