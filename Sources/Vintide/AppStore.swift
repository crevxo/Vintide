import AppKit
import Foundation

@MainActor
final class AppStore: ObservableObject {
    @Published var apps: [WindowsApp] = [] {
        didSet {
            if !isLoadingLibrary {
                saveLibrary()
            }
        }
    }
    @Published var selectedID: WindowsApp.ID?
    @Published var runStates: [WindowsApp.ID: RunState] = [:]
    @Published var notice: String?
    @Published var preferredEnginePath: String? {
        didSet {
            UserDefaults.standard.set(preferredEnginePath, forKey: Self.engineDefaultsKey)
            refreshEngine()
        }
    }
    @Published private(set) var engine: WineEngine?
    @Published private(set) var engineInstallState: EngineInstallState
    @Published var needsRosettaConfirmation = false
    @Published private(set) var isInstallingRosetta = false
    @Published private(set) var update: AppUpdate?
    @Published private(set) var isCheckingForUpdate = false
    @Published var isUpdateAvailable = false

    private static let engineDefaultsKey = "preferredWineExecutable"
    private let supportURL: URL
    private let libraryURL: URL
    private let runner: WineRunner
    private let engineInstaller: EngineInstaller
    private let macAppExporter: MacAppExporter
    private var pendingLaunches: Set<WindowsApp.ID> = []
    private var isLoadingLibrary = false

    init(supportURL: URL? = nil) {
        let resolvedSupportURL = supportURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appending(path: "Vintide", directoryHint: .isDirectory)

        self.supportURL = resolvedSupportURL
        self.libraryURL = resolvedSupportURL.appending(path: "Library.json")
        self.runner = WineRunner(supportURL: resolvedSupportURL)
        let installer = EngineInstaller(supportURL: resolvedSupportURL)
        self.engineInstaller = installer
        self.macAppExporter = MacAppExporter()
        let savedEnginePath = UserDefaults.standard.string(forKey: Self.engineDefaultsKey)
        self.preferredEnginePath = savedEnginePath
        let locatedEngine = WineEngine.locate(
            preferredPath: installer.isInstalled
                ? installer.wineURL.path
                : savedEnginePath
        )
        self.engine = locatedEngine
        self.engineInstallState = locatedEngine == nil ? .notInstalled : .ready
        loadLibrary()
        selectedID = apps.first?.id
    }

    var selectedApp: WindowsApp? {
        guard let selectedID else { return nil }
        return apps.first(where: { $0.id == selectedID })
    }

    var engineDescription: String {
        engine?.executableURL.path ?? "Wine not found"
    }

    @discardableResult
    func addExecutable(_ url: URL) -> WindowsApp? {
        guard url.pathExtension.lowercased() == "exe" else {
            notice = "Choose a Windows .exe file."
            return nil
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            notice = "That file no longer exists."
            return nil
        }

        if let existing = apps.first(where: {
            $0.executablePath == url.path || $0.installerPath == url.path
        }) {
            selectedID = existing.id
            return existing
        }

        let app = WindowsApp(
            name: WindowsApp.suggestedName(for: url),
            executablePath: url.path
        )
        apps.append(app)
        selectedID = app.id
        notice = nil
        return app
    }

    func openExecutable(_ url: URL) {
        guard let app = addExecutable(url) else { return }
        launch(app)
    }

    func chooseExecutable() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Windows app"
        panel.prompt = "Add App"
        panel.allowedContentTypes = [.exe]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openExecutable(url)
    }

    func chooseEngine() {
        let panel = NSOpenPanel()
        panel.title = "Choose the Wine executable"
        panel.prompt = "Use Wine"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard WineEngine.isRunnable(url) else {
            notice = "That file is not executable."
            return
        }
        preferredEnginePath = url.path
        notice = nil
    }

    func launch(_ app: WindowsApp) {
        if RosettaSupport.isNeeded {
            pendingLaunches.insert(app.id)
            needsRosettaConfirmation = true
            return
        }
        if engine == nil {
            installEngineAndLaunch(app)
            return
        }
        launchWithAvailableEngine(app)
    }

    func installRosetta() {
        isInstallingRosetta = true
        Task {
            do {
                try await RosettaSupport.install()
                isInstallingRosetta = false
                let launches = pendingLaunches
                pendingLaunches.removeAll()
                for id in launches {
                    if let queuedApp = apps.first(where: { $0.id == id }) {
                        launch(queuedApp)
                    }
                }
            } catch {
                isInstallingRosetta = false
                pendingLaunches.removeAll()
                notice = error.localizedDescription
            }
        }
    }

    func cancelRosettaInstallation() {
        pendingLaunches.removeAll()
        needsRosettaConfirmation = false
    }

    private func launchWithAvailableEngine(_ app: WindowsApp) {
        do {
            try runner.launch(app, engine: engine) { [weak self] state in
                Task { @MainActor in
                    self?.runStates[app.id] = state
                }
            } installedAppFound: { [weak self] executableURL in
                Task { @MainActor in
                    self?.completeInstallerHandOff(for: app.id, executableURL: executableURL)
                }
            }
            notice = nil
        } catch {
            runStates[app.id] = .failed(error.localizedDescription)
            notice = error.localizedDescription
        }
    }

    private func completeInstallerHandOff(for id: WindowsApp.ID, executableURL: URL) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        var installedApp = apps[index]
        installedApp.installerPath = installedApp.installerPath ?? installedApp.executablePath
        installedApp.executablePath = executableURL.path
        installedApp.arguments = ""
        if InstallerHandOff.isGenericInstallerName(installedApp.name) {
            installedApp.name = WindowsApp.suggestedName(for: executableURL)
        }
        apps[index] = installedApp
        notice = "\(installedApp.name) is ready. Vintide will open it directly next time."
    }

    private func installEngineAndLaunch(_ app: WindowsApp) {
        pendingLaunches.insert(app.id)
        guard !engineInstallState.isBusy else { return }

        Task {
            do {
                try await engineInstaller.install { [weak self] state in
                    self?.engineInstallState = state
                }
                engine = WineEngine.locate(preferredPath: engineInstaller.wineURL.path)
                let launches = pendingLaunches
                pendingLaunches.removeAll()
                for id in launches {
                    if let queuedApp = apps.first(where: { $0.id == id }) {
                        launchWithAvailableEngine(queuedApp)
                    }
                }
            } catch {
                engineInstallState = .failed(error.localizedDescription)
                pendingLaunches.removeAll()
                notice = error.localizedDescription
            }
        }
    }

    func update(_ app: WindowsApp) {
        guard let index = apps.firstIndex(where: { $0.id == app.id }) else { return }
        guard apps[index] != app else { return }
        apps[index] = app
    }

    func remove(_ app: WindowsApp, deletePrefix: Bool) {
        if deletePrefix {
            try? FileManager.default.removeItem(at: runner.prefixURL(for: app))
        }
        apps.removeAll(where: { $0.id == app.id })
        runStates[app.id] = nil
        selectedID = apps.first?.id
    }

    func revealExecutable(_ app: WindowsApp) {
        NSWorkspace.shared.activateFileViewerSelecting([app.executableURL])
    }

    func makeMacApp(_ app: WindowsApp) {
        do {
            let iconURL = Bundle.main.resourceURL?.appending(path: "AppIcon.icns")
            let appURL = try macAppExporter.export(app, iconURL: iconURL)
            NSWorkspace.shared.activateFileViewerSelecting([appURL])
            notice = "\(app.name).app is in Applications › Vintide Apps."
        } catch {
            notice = error.localizedDescription
        }
    }

    func refreshEngine() {
        let installedPath = engineInstaller.isInstalled ? engineInstaller.wineURL.path : preferredEnginePath
        engine = WineEngine.locate(preferredPath: installedPath)
        engineInstallState = engine == nil ? .notInstalled : .ready
    }

    func checkForUpdates() {
        guard !isCheckingForUpdate else { return }
        isCheckingForUpdate = true
        let currentVersion = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.0.0"

        Task {
            defer { isCheckingForUpdate = false }
            do {
                if let update = try await UpdateChecker.latest(currentVersion: currentVersion) {
                    self.update = update
                    isUpdateAvailable = true
                }
            } catch {
                // Updates are optional; a failed check should not interrupt launching an app.
            }
        }
    }

    func openUpdate() {
        guard let update else { return }
        NSWorkspace.shared.open(update.releaseURL)
    }

    private func loadLibrary() {
        guard let data = try? Data(contentsOf: libraryURL),
              let decoded = try? JSONDecoder().decode([WindowsApp].self, from: data) else {
            return
        }

        isLoadingLibrary = true
        defer { isLoadingLibrary = false }
        apps = decoded
    }

    private func saveLibrary() {
        do {
            try FileManager.default.createDirectory(
                at: supportURL,
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(apps)
            try data.write(to: libraryURL, options: .atomic)
        } catch {
            notice = "Could not save the app list."
        }
    }
}
