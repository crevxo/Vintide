import Foundation
import Testing
@testable import Vintide

@Test func suggestedNameUsesFileName() {
    let url = URL(fileURLWithPath: "/Users/example/Downloads/Notepad++.exe")
    #expect(WindowsApp.suggestedName(for: url) == "Notepad++")
}

@Test func prefixNamesAreStableAndLowercase() {
    let id = UUID(uuidString: "A8E12345-12EF-47A3-9F00-123456789ABC")!
    let app = WindowsApp(id: id, name: "Test", executablePath: "/tmp/test.exe")
    #expect(app.prefixFolderName == "a8e12345-12ef-47a3-9f00-123456789abc")
}

@Test func argumentsSupportQuotesAndEscapes() {
    let parsed = ArgumentParser.parse(#"--name "Jane Doe" --path C:\Games\Save"#)
    #expect(parsed == ["--name", "Jane Doe", "--path", "C:\\Games\\Save"])
}

@Test func emptyArgumentsStayEmpty() {
    #expect(ArgumentParser.parse("   ").isEmpty)
}

@Test func installerHandOffRecognizesInstallers() {
    let installer = WindowsApp(name: "Setup", executablePath: "/Downloads/setup.exe")
    let portable = WindowsApp(name: "Paint", executablePath: "/Downloads/paint.exe")
    #expect(InstallerHandOff.shouldWatch(installer))
    #expect(!InstallerHandOff.shouldWatch(portable))
}

@Test func installerHandOffPrefersMainProgram() {
    let main = URL(fileURLWithPath: "/prefix/drive_c/Program Files/Acme/Acme.exe")
    let updater = URL(fileURLWithPath: "/prefix/drive_c/Program Files/Acme/AcmeUpdater.exe")
    let system = URL(fileURLWithPath: "/prefix/drive_c/windows/system32/helper.exe")

    #expect(InstallerHandOff.score(main, appName: "Acme") > InstallerHandOff.score(updater, appName: "Acme"))
    #expect(InstallerHandOff.score(main, appName: "Acme") > InstallerHandOff.score(system, appName: "Acme"))
}

@Test func installerHandOffFindsNewMainExecutable() throws {
    let prefix = FileManager.default.temporaryDirectory
        .appending(path: "Vintide-HandOff-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: prefix) }

    let programFolder = prefix.appending(path: "drive_c/Program Files/Acme", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: programFolder, withIntermediateDirectories: true)
    let main = programFolder.appending(path: "Acme.exe")
    let updater = programFolder.appending(path: "AcmeUpdater.exe")
    try Data().write(to: main)
    try Data().write(to: updater)

    #expect(InstallerHandOff.installedApp(in: prefix, excluding: [], appName: "Acme") == main)
}
