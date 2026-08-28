import Foundation

enum ExecutableFinder {
    private static let maximumResults = 8
    private static let resourceKeys: Set<URLResourceKey> = [
        .contentModificationDateKey,
        .isRegularFileKey
    ]

    static func nearbyExecutables(fileManager: FileManager = .default) -> [URL] {
        let folders = [
            fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first,
            fileManager.urls(for: .desktopDirectory, in: .userDomainMask).first
        ].compactMap { $0 }
        return executables(in: folders, fileManager: fileManager)
    }

    static func executables(in folders: [URL], fileManager: FileManager = .default) -> [URL] {
        let candidates: [(url: URL, modified: Date)] = folders.flatMap { folder in
            (try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ))?.compactMap { url in
                guard url.pathExtension.caseInsensitiveCompare("exe") == .orderedSame,
                      let values = try? url.resourceValues(forKeys: resourceKeys),
                      values.isRegularFile == true else {
                    return nil
                }
                return (url, values.contentModificationDate ?? .distantPast)
            } ?? []
        }

        return candidates
            .sorted { $0.modified > $1.modified }
            .prefix(maximumResults)
            .map(\.url)
    }
}
