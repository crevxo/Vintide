#!/usr/bin/env swift

import Foundation

let projectURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let htmlURL = projectURL.appending(path: "Supporting/AppIcon.html")
let pngURL = projectURL.appending(path: "Supporting/AppIcon.png")
let temporaryURL = FileManager.default.temporaryDirectory
    .appending(path: "Vintide-HTML-Icon-\(UUID().uuidString)", directoryHint: .isDirectory)

try FileManager.default.createDirectory(at: temporaryURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporaryURL) }

let html = try String(contentsOf: htmlURL, encoding: .utf8)
guard let start = html.range(of: "<svg "),
      let end = html.range(of: "</svg>", range: start.lowerBound..<html.endIndex) else {
    throw CocoaError(.fileReadCorruptFile)
}

let svg = String(html[start.lowerBound..<end.upperBound])
let svgURL = temporaryURL.appending(path: "AppIcon.svg")
try svg.write(to: svgURL, atomically: true, encoding: .utf8)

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
