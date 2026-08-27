import Foundation

struct WineEngine: Equatable, Sendable {
    let executableURL: URL

    static let commonPaths = [
        "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine64",
        "/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine64",
        "/opt/homebrew/bin/wine64",
        "/opt/homebrew/bin/wine",
        "/usr/local/bin/wine64",
        "/usr/local/bin/wine"
    ]

    static func locate(preferredPath: String? = nil) -> WineEngine? {
        let candidates = [preferredPath].compactMap { $0 } + commonPaths
        return candidates.lazy
            .map(URL.init(fileURLWithPath:))
            .first(where: isRunnable)
            .map(WineEngine.init(executableURL:))
    }

    static func isRunnable(_ url: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: url.path)
    }
}

enum WineRunnerError: LocalizedError {
    case engineMissing
    case executableMissing
    case launchFailed(String)

    var errorDescription: String? {
        switch self {
        case .engineMissing:
            "Wine is not installed. Choose a Wine executable in Settings."
        case .executableMissing:
            "The Windows app has moved or was deleted."
        case .launchFailed(let message):
            "Could not open the app: \(message)"
        }
    }
}

final class WineRunner: @unchecked Sendable {
    private let supportURL: URL

    init(supportURL: URL) {
        self.supportURL = supportURL
    }

    func prefixURL(for app: WindowsApp) -> URL {
        supportURL
            .appending(path: "Prefixes", directoryHint: .isDirectory)
            .appending(path: app.prefixFolderName, directoryHint: .isDirectory)
    }

    func launch(
        _ app: WindowsApp,
        engine: WineEngine?,
        stateChanged: @escaping @Sendable (RunState) -> Void,
        installedAppFound: @escaping @Sendable (URL) -> Void
    ) throws {
        guard let engine else { throw WineRunnerError.engineMissing }
        guard FileManager.default.fileExists(atPath: app.executablePath) else {
            throw WineRunnerError.executableMissing
        }

        let prefix = prefixURL(for: app)
        try FileManager.default.createDirectory(
            at: prefix,
            withIntermediateDirectories: true
        )
        let watchedExecutables = InstallerHandOff.shouldWatch(app)
            ? InstallerHandOff.executablePaths(in: prefix)
            : nil

        let process = Process()
        process.executableURL = engine.executableURL
        process.arguments = [app.executablePath] + ArgumentParser.parse(app.arguments)
        process.currentDirectoryURL = app.executableURL.deletingLastPathComponent()

        var environment = ProcessInfo.processInfo.environment
        environment["WINEPREFIX"] = prefix.path
        environment["WINEDEBUG"] = "-all"
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { process in
            if let watchedExecutables,
               let installedApp = InstallerHandOff.installedApp(
                   in: prefix,
                   excluding: watchedExecutables,
                   appName: app.name
               ) {
                installedAppFound(installedApp)
            }
            stateChanged(process.terminationStatus == 0 ? .idle : .failed("Exited with code \(process.terminationStatus)"))
        }

        stateChanged(.starting)
        do {
            try process.run()
            stateChanged(.running)
        } catch {
            throw WineRunnerError.launchFailed(error.localizedDescription)
        }
    }
}
