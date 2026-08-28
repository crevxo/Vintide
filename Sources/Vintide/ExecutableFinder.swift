import Foundation

enum ExecutableFinder {
    private static let maximumResults = 8

    static func nearbyExecutables(fileManager: FileManager = .default) -> [URL] {
        let folders = [
            fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first,
            fileManager.urls(for: .desktopDirectory, in: .userDomainMask).first
        ].compactMap { $0 }
        return executables(in: folders, fileManager: fileManager)
    }

    static func executables(in folders: [URL], fileManager: FileManager = .default) -> [URL] {
        let properties: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let candidates = folders.flatMap { folder in
            (try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: Array(properties),
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )) ?? []
        }

        return candidates
            .filter { url in
                guard url.pathExtension.caseInsensitiveCompare("exe") == .orderedSame else {
                    return false
                }
                return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            }
            .sorted {
                let leftDate = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rightDate = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return leftDate > rightDate
            }
            .prefix(maximumResults)
            .map { $0 }
    }
}
