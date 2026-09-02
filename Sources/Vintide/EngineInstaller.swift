import CryptoKit
import Foundation

enum EngineInstallState: Equatable, Sendable {
    case notInstalled
    case downloading(Double)
    case installing
    case ready
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .downloading, .installing: true
        default: false
        }
    }

    var label: String {
        switch self {
        case .notInstalled: "Downloads when first needed"
        case .downloading(let progress): "Downloading Wine… \(Int(progress * 100))%"
        case .installing: "Finishing setup…"
        case .ready: "Ready"
        case .failed(let message): message
        }
    }
}

enum EngineInstallError: LocalizedError {
    case badDownload
    case extractionFailed
    case engineMissing

    var errorDescription: String? {
        switch self {
        case .badDownload:
            "The Wine download did not pass its safety check."
        case .extractionFailed:
            "Wine could not be installed."
        case .engineMissing:
            "The Wine download did not contain the expected files."
        }
    }
}

struct EngineInstaller: Sendable {
    // Wine devel 11.16 packaged for macOS by Gcenx. The release is an LGPL Wine build.
    static let downloadURL = URL(string: "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.16/wine-devel-11.16-osx64.tar.xz")!
    static let archiveSHA256 = "6f9af818b7af6001aeed7818cb32bf0155598c5ea4e3b33380a03cf814e033cd"

    let supportURL: URL

    var engineFolderURL: URL {
        supportURL.appending(path: "Engine/Wine Devel.app", directoryHint: .isDirectory)
    }

    var wineURL: URL {
        engineFolderURL.appending(path: "Contents/Resources/wine/bin/wine")
    }

    var isInstalled: Bool {
        WineEngine.isRunnable(wineURL)
    }

    func install(stateChanged: @escaping @MainActor (EngineInstallState) -> Void) async throws {
        if isInstalled {
            await stateChanged(.ready)
            return
        }

        await stateChanged(.downloading(0))
        let downloader = EngineDownloader { progress in
            Task { @MainActor in stateChanged(.downloading(progress)) }
        }
        let (archiveURL, response) = try await downloader.download(from: Self.downloadURL)
        defer { try? FileManager.default.removeItem(at: archiveURL) }
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw EngineInstallError.badDownload
        }
        guard try Self.sha256(of: archiveURL) == Self.archiveSHA256 else {
            throw EngineInstallError.badDownload
        }

        await stateChanged(.installing)
        try await Task.detached(priority: .userInitiated) {
            try extract(archiveURL: archiveURL)
        }.value

        guard isInstalled else { throw EngineInstallError.engineMissing }
        await stateChanged(.ready)
    }

    private func extract(archiveURL: URL) throws {
        let fileManager = FileManager.default
        let stagingURL = fileManager.temporaryDirectory
            .appending(path: "Vintide-Engine-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: stagingURL) }
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xf", archiveURL.path, "-C", stagingURL.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw EngineInstallError.extractionFailed
        }

        let stagedEngineURL = stagingURL.appending(path: "Wine Devel.app", directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: stagedEngineURL.path) else {
            throw EngineInstallError.engineMissing
        }

        let engineParentURL = engineFolderURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: engineParentURL, withIntermediateDirectories: true)
        try replaceEngine(at: engineFolderURL, with: stagedEngineURL, fileManager: fileManager)
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hash = SHA256()
        while true {
            let data = try handle.read(upToCount: 1_048_576) ?? Data()
            if data.isEmpty { break }
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func replaceEngine(at destinationURL: URL, with stagingURL: URL, fileManager: FileManager) throws {
        guard fileManager.fileExists(atPath: destinationURL.path) else {
            try fileManager.moveItem(at: stagingURL, to: destinationURL)
            return
        }

        let backupURL = destinationURL.deletingLastPathComponent()
            .appending(path: ".Vintide-Engine-Backup-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.moveItem(at: destinationURL, to: backupURL)
        do {
            try fileManager.moveItem(at: stagingURL, to: destinationURL)
            try? fileManager.removeItem(at: backupURL)
        } catch {
            try? fileManager.moveItem(at: backupURL, to: destinationURL)
            throw error
        }
    }
}

private final class EngineDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let progressChanged: @Sendable (Double) -> Void
    private var session: URLSession?
    private var downloadedURL: URL?
    private var continuation: CheckedContinuation<(URL, URLResponse), Error>?
    private var lastReportedProgress = -1

    init(progressChanged: @escaping @Sendable (Double) -> Void) {
        self.progressChanged = progressChanged
    }

    func download(from url: URL) async throws -> (URL, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let queue = OperationQueue()
            queue.maxConcurrentOperationCount = 1
            let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: queue)
            self.session = session
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
        let percentage = Int(progress * 100)
        guard percentage > lastReportedProgress else { return }
        lastReportedProgress = percentage
        progressChanged(progress)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let savedURL = FileManager.default.temporaryDirectory
            .appending(path: "Vintide-Wine-\(UUID().uuidString).tar.xz")
        do {
            try FileManager.default.moveItem(at: location, to: savedURL)
            downloadedURL = savedURL
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error {
            finish(.failure(error))
        } else if let downloadedURL, let response = task.response {
            finish(.success((downloadedURL, response)))
        } else {
            finish(.failure(EngineInstallError.badDownload))
        }
    }

    private func finish(_ result: Result<(URL, URLResponse), Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
        session?.finishTasksAndInvalidate()
        session = nil
    }
}
