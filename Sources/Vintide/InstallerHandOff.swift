import Foundation

enum InstallerHandOff {
    private static let installerTerms = ["setup", "install", "installer", "bootstrap"]
    private static let rejectedTerms = [
        "unins", "uninstall", "update", "updater", "crash", "report",
        "helper", "service", "redist", "vcredist", "vc_redist", "dotnet"
    ]

    static func shouldWatch(_ app: WindowsApp) -> Bool {
        let name = app.executableURL.deletingPathExtension().lastPathComponent.lowercased()
        return installerTerms.contains(where: name.contains)
    }

    static func executablePaths(in prefixURL: URL) -> Set<String> {
        let driveURL = prefixURL.appending(path: "drive_c", directoryHint: .isDirectory)
        guard let enumerator = FileManager.default.enumerator(
            at: driveURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var paths: Set<String> = []
        for case let url as URL in enumerator where url.pathExtension.lowercased() == "exe" {
            paths.insert(url.standardizedFileURL.path)
        }
        return paths
    }

    static func installedApp(
        in prefixURL: URL,
        excluding previousPaths: Set<String>,
        appName: String
    ) -> URL? {
        let newPaths = executablePaths(in: prefixURL).subtracting(previousPaths)
        let candidates = newPaths.compactMap { path -> (url: URL, score: Int)? in
            let url = URL(fileURLWithPath: path)
            let score = score(url, appName: appName)
            return score > 0 ? (url, score) : nil
        }
        return candidates
            .sorted {
                $0.score == $1.score
                    ? $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending
                    : $0.score > $1.score
            }
            .first?
            .url
    }

    static func score(_ url: URL, appName: String) -> Int {
        let path = url.path.lowercased()
        let fileName = url.deletingPathExtension().lastPathComponent.lowercased()

        if path.contains("/windows/") ||
            path.contains("/appdata/local/temp/") ||
            rejectedTerms.contains(where: fileName.contains) {
            return -100
        }

        var score = 10
        if path.contains("/program files/") || path.contains("/program files (x86)/") {
            score += 80
        }

        let wantedName = normalized(appName)
        let candidateName = normalized(fileName)
        if !wantedName.isEmpty && !installerTerms.contains(wantedName) {
            if candidateName == wantedName { score += 100 }
            else if candidateName.contains(wantedName) || wantedName.contains(candidateName) { score += 45 }
        }

        score += max(0, 24 - url.pathComponents.count)
        return score
    }

    static func isGenericInstallerName(_ name: String) -> Bool {
        let normalizedName = normalized(name)
        return installerTerms.contains(where: normalizedName.contains)
    }

    private static func normalized(_ value: String) -> String {
        value.lowercased().filter(\.isLetter)
    }
}
