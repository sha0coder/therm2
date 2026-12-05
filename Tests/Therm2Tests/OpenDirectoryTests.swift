import AppKit
import Testing
@testable import Therm2

@Suite(.serialized) @MainActor
struct OpenDirectoryTests {
    init() { _ = NSApplication.shared }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Therm2Tests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.resolvingSymlinksInPath()
    }

    @Test func openedURLsMapToExistingDirectories() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("notes.txt")
        try Data("x".utf8).write(to: file)
        let missing = directory.appendingPathComponent("missing")
        let remote = try #require(URL(string: "https://example.com/folder"))

        // A folder opens itself, a file opens its folder, and anything else is ignored.
        #expect(AppDelegate.directories(for: [directory, file, missing, remote]) == [directory.path, directory.path])
        #expect(AppDelegate.directories(for: []).isEmpty)
    }

    @Test func foldersOpenedBeforeLaunchWaitForTheApp() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let delegate = AppDelegate()
        let windows = NSApp.windows.count
        // Fonts and menus are not ready yet, so nothing may open until launch finishes.
        delegate.application(NSApp, open: [directory])
        #expect(NSApp.windows.count == windows)
    }

    @Test func newTabStartsInTheRequestedDirectoryUnlessACommandSetsOne() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let controller = TerminalWindowController()
        let window = try #require(controller.window)
        defer { window.close() }

        controller.newTab(directory: directory.path)
        #expect(controller.selectedTab?.activePane.directory == directory.path)

        let command = try LaunchCommand.parse(["-e", "/bin/sh", "-c", "read -r line"], directory: NSHomeDirectory())
        controller.newTab(command: command, directory: directory.path)
        #expect(controller.selectedTab?.activePane.directory == NSHomeDirectory())
    }

    @Test func dockMenuOffersNewWindowHandledByTheDelegate() throws {
        let delegate = AppDelegate()
        let menu = try #require(delegate.applicationDockMenu(NSApp))
        let item = try #require(menu.items.first { $0.title == "New Window" })
        #expect(item.target === delegate)
        let action = try #require(item.action)
        #expect(delegate.responds(to: action))
    }
}
