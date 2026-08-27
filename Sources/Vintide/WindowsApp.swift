import Foundation

struct WindowsApp: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var executablePath: String
    var installerPath: String?
    var arguments: String
    let dateAdded: Date

    init(
        id: UUID = UUID(),
        name: String,
        executablePath: String,
        installerPath: String? = nil,
        arguments: String = "",
        dateAdded: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.executablePath = executablePath
        self.installerPath = installerPath
        self.arguments = arguments
        self.dateAdded = dateAdded
    }

    var executableURL: URL {
        URL(fileURLWithPath: executablePath)
    }

    var prefixFolderName: String {
        id.uuidString.lowercased()
    }

    static func suggestedName(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }
}

enum RunState: Equatable, Sendable {
    case idle
    case starting
    case running
    case failed(String)

    var label: String {
        switch self {
        case .idle: "Ready"
        case .starting: "Starting…"
        case .running: "Running"
        case .failed(let message): message
        }
    }
}
