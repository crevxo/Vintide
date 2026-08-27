#!/usr/bin/env swift

import Foundation

let projectURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let svgURL = projectURL.appending(path: "Supporting/AppIcon.svg")
let pngURL = projectURL.appending(path: "Supporting/AppIcon.png")
let temporaryURL = FileManager.default.temporaryDirectory
    .appending(path: "Vintide-SVG-Icon-\(UUID().uuidString)", directoryHint: .isDirectory)

try FileManager.default.createDirectory(at: temporaryURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporaryURL) }

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
process.arguments = ["-t", "-s", "1024", "-o", temporaryURL.path, svgURL.path]
process.standardOutput = FileHandle.nullDevice
process.standardError = FileHandle.nullDevice
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    throw CocoaError(.fileReadUnknown)
}

let renderedURL = temporaryURL.appending(path: "AppIcon.svg.png")
guard FileManager.default.fileExists(atPath: renderedURL.path) else {
    throw CocoaError(.fileNoSuchFile)
}

if FileManager.default.fileExists(atPath: pngURL.path) {
    try FileManager.default.removeItem(at: pngURL)
}
try FileManager.default.copyItem(at: renderedURL, to: pngURL)
print(pngURL.path)
