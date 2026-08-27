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
