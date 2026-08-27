#!/usr/bin/env swift

import Foundation

let projectURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourceURL = projectURL.appending(path: "Supporting/AppIcon.png")
let outputURL = projectURL.appending(path: "Supporting/AppIcon.icns")
let temporaryURL = FileManager.default.temporaryDirectory
    .appending(path: "Vintide-Icon-\(UUID().uuidString)", directoryHint: .isDirectory)

try FileManager.default.createDirectory(at: temporaryURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporaryURL) }

let representations: [(type: String, size: Int)] = [
    ("icp4", 16),
    ("icp5", 32), ("ic11", 32),
    ("icp6", 64), ("ic12", 64),
    ("ic07", 128),
    ("ic08", 256), ("ic13", 256),
    ("ic09", 512), ("ic14", 512),
    ("ic10", 1024)
]

func bigEndianData(_ value: UInt32) -> Data {
    var value = value.bigEndian
    return Data(bytes: &value, count: MemoryLayout<UInt32>.size)
}

var chunks = Data()
var renderedBySize: [Int: Data] = [:]

for representation in representations {
    let pngData: Data
    if let rendered = renderedBySize[representation.size] {
        pngData = rendered
    } else {
        let pngURL = temporaryURL.appending(path: "\(representation.size).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
        process.arguments = [
            "-z", "\(representation.size)", "\(representation.size)",
            sourceURL.path,
            "--out", pngURL.path
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        pngData = try Data(contentsOf: pngURL)
        renderedBySize[representation.size] = pngData
    }

    chunks.append(representation.type.data(using: .ascii)!)
    chunks.append(bigEndianData(UInt32(pngData.count + 8)))
    chunks.append(pngData)
}

var icon = Data("icns".utf8)
icon.append(bigEndianData(UInt32(chunks.count + 8)))
icon.append(chunks)
try icon.write(to: outputURL, options: .atomic)
print(outputURL.path)
