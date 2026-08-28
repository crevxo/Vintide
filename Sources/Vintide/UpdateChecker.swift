import Foundation

struct AppUpdate: Equatable, Sendable {
    let version: String
    let releaseURL: URL
}

enum UpdateChecker {
    static let repository = "crevxo/Vintide-releases"

    static func latest(currentVersion: String) async throws -> AppUpdate? {
        let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Vintide/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            return nil
        }
        guard response.statusCode != 404 else {
            return nil
        }
        guard (200...299).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
        guard !release.draft,
              !release.prerelease,
              Version(release.tagName) > Version(currentVersion) else {
            return nil
        }
        return AppUpdate(version: release.tagName, releaseURL: release.htmlURL)
    }
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let htmlURL: URL
    let draft: Bool
    let prerelease: Bool

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case draft
        case prerelease
    }
}

struct Version: Comparable, Sendable {
    private let components: [Int]
    private let isPrerelease: Bool

    init(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = trimmed.hasPrefix("v") ? String(trimmed.dropFirst()) : trimmed
        isPrerelease = version.contains("-")
        components = version.split(separator: ".").map {
            Int($0.prefix(while: \.isNumber)) ?? 0
        }
    }

    static func < (lhs: Version, rhs: Version) -> Bool {
        let length = max(lhs.components.count, rhs.components.count)
        for index in 0..<length {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return left < right
            }
        }
        return lhs.isPrerelease && !rhs.isPrerelease
    }

    static func == (lhs: Version, rhs: Version) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }
}
