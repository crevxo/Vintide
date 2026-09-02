import Foundation

enum MacAppExporterError: LocalizedError {
    case couldNotCreateApp

    var errorDescription: String? {
        "The Mac app could not be created."
    }
}

struct MacAppExporter {
    let applicationsURL: URL

    init(applicationsURL: URL? = nil) {
        self.applicationsURL = applicationsURL ?? FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Applications/Vintide Apps", directoryHint: .isDirectory)
    }

    func export(_ app: WindowsApp, iconURL: URL?) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: applicationsURL, withIntermediateDirectories: true)

        let destinationURL = availableDestination(for: app)
        let stagingURL = applicationsURL
            .appending(path: ".Vintide-\(UUID().uuidString).app", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: stagingURL) }

        let contentsURL = stagingURL.appending(path: "Contents", directoryHint: .isDirectory)
        let macOSURL = contentsURL.appending(path: "MacOS", directoryHint: .isDirectory)
        let resourcesURL = contentsURL.appending(path: "Resources", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: macOSURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: resourcesURL, withIntermediateDirectories: true)

        let executableName = "Open \(safeFileName(app.name))"
        let launcherURL = macOSURL.appending(path: executableName)
        let launcher = """
        #!/bin/zsh
        /usr/bin/open -b com.crevxo.vintide \(shellQuoted(app.installerPath ?? app.executablePath))
        """
        try Data(launcher.utf8).write(to: launcherURL, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcherURL.path)

        let identifier = app.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let info: [String: Any] = [
            "CFBundleDisplayName": app.name,
            "CFBundleExecutable": executableName,
            "CFBundleIdentifier": "com.crevxo.vintide.app.\(identifier)",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": app.name,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSMinimumSystemVersion": "14.0",
            "NSHighResolutionCapable": true,
            "VintideAppID": app.id.uuidString,
            "CFBundleIconFile": "AppIcon"
        ]
        let plist = try PropertyListSerialization.data(
            fromPropertyList: info,
            format: .xml,
            options: 0
        )
        try plist.write(to: contentsURL.appending(path: "Info.plist"), options: .atomic)

        if let iconURL, fileManager.fileExists(atPath: iconURL.path) {
            try fileManager.copyItem(
                at: iconURL,
                to: resourcesURL.appending(path: "AppIcon.icns")
            )
        }

        try sign(stagingURL)

        try replaceItem(at: destinationURL, with: stagingURL, fileManager: fileManager)
        return destinationURL
    }

    private func availableDestination(for app: WindowsApp) -> URL {
        let baseName = safeFileName(app.name)
        let firstChoice = applicationsURL.appending(path: "\(baseName).app", directoryHint: .isDirectory)
        if canReplace(firstChoice, appID: app.id) { return firstChoice }

        var number = 1
        while true {
            let suffix = number == 1 ? " (Vintide)" : " (Vintide \(number))"
            let candidate = applicationsURL
                .appending(path: "\(baseName)\(suffix).app", directoryHint: .isDirectory)
            if canReplace(candidate, appID: app.id) { return candidate }
            number += 1
        }
    }

    private func canReplace(_ url: URL, appID: WindowsApp.ID) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        let plistURL = url.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let values = plist as? [String: Any] else {
            return false
        }
        return values["VintideAppID"] as? String == appID.uuidString
    }

    private func sign(_ appURL: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--force", "--sign", "-", appURL.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw MacAppExporterError.couldNotCreateApp
        }
    }

    private func replaceItem(at destinationURL: URL, with stagingURL: URL, fileManager: FileManager) throws {
        guard fileManager.fileExists(atPath: destinationURL.path) else {
            try fileManager.moveItem(at: stagingURL, to: destinationURL)
            return
        }

        let backupURL = applicationsURL
            .appending(path: ".Vintide-Backup-\(UUID().uuidString).app", directoryHint: .isDirectory)
        try fileManager.moveItem(at: destinationURL, to: backupURL)
        do {
            try fileManager.moveItem(at: stagingURL, to: destinationURL)
            try? fileManager.removeItem(at: backupURL)
        } catch {
            try? fileManager.moveItem(at: backupURL, to: destinationURL)
            throw error
        }
    }

    private func safeFileName(_ value: String) -> String {
        let cleaned = value
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Windows App" : cleaned
    }

    private func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
