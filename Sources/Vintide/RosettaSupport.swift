import Foundation

enum RosettaError: LocalizedError {
    case installationFailed

    var errorDescription: String? {
        "Rosetta could not be installed. You can install it later from macOS Software Update."
    }
}

enum RosettaSupport {
    static var isNeeded: Bool {
        #if arch(arm64)
        !isInstalled
        #else
        false
        #endif
    }

    static var isInstalled: Bool {
        #if arch(arm64)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/pkgutil")
        process.arguments = ["--pkg-info", "com.apple.pkg.RosettaUpdateAuto"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
        #else
        true
        #endif
    }

    static func install() async throws {
        #if arch(arm64)
        let status = try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/softwareupdate")
            process.arguments = ["--install-rosetta", "--agree-to-license"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        }.value
        guard status == 0 else { throw RosettaError.installationFailed }
        #endif
    }
}
