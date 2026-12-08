import AppKit
@testable import SwiftTerm
import Testing
@testable import Therm2

@Suite(.serialized) @MainActor
struct PageKeyTests {
    init() { _ = NSApplication.shared }

    private func key(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        // Real page keys always carry the function flag.
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers.union(.function),
                                      timestamp: 0, windowNumber: 0, context: nil, characters: "",
                                      charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }

    @Test func pageKeysGoToTheProgramAndShiftScrollsTheHistory() {
        let action = TerminalPane.pageKeyAction
        #expect(action(116, [.function]) == .send(Array("\u{1b}[5~".utf8)))
        #expect(action(121, [.function]) == .send(Array("\u{1b}[6~".utf8)))
        #expect(action(116, [.function, .shift]) == .scroll(up: true))
        #expect(action(121, [.function, .shift]) == .scroll(up: false))
        // Other modifiers and other keys stay with SwiftTerm.
        #expect(action(116, [.control]) == nil)
        #expect(action(116, [.option]) == nil)
        #expect(action(116, [.command]) == nil)
        #expect(action(126, [.function]) == nil)
    }

    @Test func shiftPageKeysMoveThroughTheScrollback() throws {
        let pane = TerminalPane(directory: NSHomeDirectory())
        pane.frame = NSRect(x: 0, y: 0, width: 800, height: 400)
        pane.feed(text: (1...200).map { "line \($0)\r\n" }.joined())
        func position() -> Int { pane.withTerminal { $0.buffer.yDisp } }
        let bottom = position()
        #expect(bottom > 0)
        #expect(pane.handlePageKey(try key(116, .shift)))
        #expect(position() < bottom)
        #expect(pane.handlePageKey(try key(121, .shift)))
        #expect(position() == bottom)
        // Unmodified keys are consumed for the program and leave the view where it is.
        #expect(pane.handlePageKey(try key(116)))
        #expect(position() == bottom)
        #expect(!pane.handlePageKey(try key(126)))
    }

    @Test func aProgramReceivesUnmodifiedPageKeys() async throws {
        let preferences = Preferences.shared
        let original = preferences.startCommand
        defer { preferences.startCommand = original ?? "" }
        preferences.startCommand = "/bin/sh -c 'stty raw -echo; printf READY; dd bs=1 count=8 2>/dev/null | od -An -c; sleep 5'"
        let pane = TerminalPane(directory: NSHomeDirectory())
        pane.start()
        defer { pane.stop() }
        let deadline = ContinuousClock.now + .seconds(5)
        func output() -> String { String(decoding: pane.getBufferAsData(), as: UTF8.self) }
        while !output().contains("READY"), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(pane.handlePageKey(try key(116)))
        #expect(pane.handlePageKey(try key(121)))
        while !output().contains("6   ~"), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(output().contains("033   [   5   ~ 033   [   6   ~"))
    }

    @Test func theWindowRoutesPageKeysToTheFocusedPane() async throws {
        let preferences = Preferences.shared
        let original = preferences.startCommand
        defer { preferences.startCommand = original ?? "" }
        preferences.startCommand = "/bin/sh -c 'stty raw -echo; printf READY; dd bs=1 count=8 2>/dev/null | od -An -c; sleep 5'"
        let controller = TerminalWindowController()
        let window = try #require(controller.window)
        defer { window.close() }
        controller.newTab()
        window.makeKeyAndOrderFront(nil)
        let pane = try #require(controller.selectedTab?.activePane)
        #expect(window.firstResponder === pane)
        let deadline = ContinuousClock.now + .seconds(5)
        func output() -> String { String(decoding: pane.getBufferAsData(), as: UTF8.self) }
        while !output().contains("READY"), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        window.sendEvent(try key(116))
        window.sendEvent(try key(121))
        while !output().contains("6   ~"), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(output().contains("033   [   5   ~ 033   [   6   ~"))
    }
}
