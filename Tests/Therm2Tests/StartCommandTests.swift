import Foundation
import Testing
@testable import Therm2

struct StartCommandTests {
    @Test func wordsSplitLikeAShellWithoutExpandingAnything() {
        #expect(StartCommand.words("tmux new -A -s main") == ["tmux", "new", "-A", "-s", "main"])
        #expect(StartCommand.words("  sh   -c  'echo  $HOME; ls | wc'  ") == ["sh", "-c", "echo  $HOME; ls | wc"])
        #expect(StartCommand.words(#"a "b c" d\ e "f \"g\"" 'h\i'"#) == ["a", "b c", "d e", #"f "g""#, #"h\i"#])
        #expect(StartCommand.words("cmd '' \"\"") == ["cmd", "", ""])
        #expect(StartCommand.words("pre'mid'post") == ["premidpost"])
        // Inside double quotes a backslash stays unless it escapes ", \, $ or `, as in Bash.
        #expect(StartCommand.words(#"/usr/bin/printf "%s\n" hello"#) == ["/usr/bin/printf", #"%s\n"#, "hello"])
        #expect(StartCommand.words(#"grep "\d+\.\d" file"#) == ["grep", #"\d+\.\d"#, "file"])
        #expect(StartCommand.words(#""a\\b \$HOME \`x\` \"q\"""#) == [#"a\b $HOME `x` "q""#])
        // Unquoted, a backslash escapes any character and is dropped.
        #expect(StartCommand.words(#"a\nb \d"#) == ["anb", "d"])
    }

    @Test(arguments: ["", "   ", "sh 'unbalanced", "sh \"unbalanced", "sh trailing\\"])
    func emptyOrUnbalancedLinesAreRejected(line: String) {
        #expect(StartCommand.words(line) == nil)
        #expect(StartCommand(line) == nil)
    }

    @Test func programsResolveFromAbsolutePathsAndTheSearchPath() {
        #expect(StartCommand("/bin/bash --norc") == StartCommand(executable: "/bin/bash", arguments: ["--norc"]))
        #expect(StartCommand("bash -l", path: "/nonexistent:/bin") == StartCommand(executable: "/bin/bash", arguments: ["-l"]))
        #expect(StartCommand("bash", path: "/nonexistent") == nil)
        // Relative paths, directories, and missing or non-executable files cannot run.
        #expect(StartCommand("bin/bash") == nil)
        #expect(StartCommand("/bin") == nil)
        #expect(StartCommand("/nonexistent/shell") == nil)
        #expect(StartCommand("/etc/shells") == nil)
    }

    @Test func theSearchPathKeepsTheInheritedOrderAndAddsEachExtraDirectoryOnce() {
        let original = StartCommand.extraPath
        defer { StartCommand.extraPath = original }
        StartCommand.extraPath = "/usr/bin:/therm2-extra"
        let path = StartCommand.searchPath.split(separator: ":").map(String.init)
        #expect(path.contains("/therm2-extra"))
        #expect(Set(path).count == path.count)
        let inherited = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        var seen = Set<String>()
        let unique = inherited.filter { seen.insert($0).inserted }
        #expect(Array(path.prefix(unique.count)) == unique)
    }

    @Test func aLeadingTildeInTheProgramExpandsToTheHomeDirectory() throws {
        let name = "Therm2Tests-\(UUID().uuidString)"
        let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(name)
        try Data("#!/bin/sh\n".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        #expect(StartCommand("~/\(name) ~")?.executable == url.path)
        // Only the program name expands; arguments are passed through untouched.
        #expect(StartCommand("~/\(name) ~")?.arguments == ["~"])
    }

    @Test func onlyABareShellIsALoginShellAndOnlyShellsBecomeSHELL() {
        let bash = StartCommand(executable: "/bin/bash", arguments: [])
        #expect(bash.isLoginShell)
        #expect(bash.shellEnvironment == "/bin/bash")
        let bashWithArguments = StartCommand(executable: "/bin/bash", arguments: ["--norc"])
        #expect(!bashWithArguments.isLoginShell)
        #expect(bashWithArguments.shellEnvironment == "/bin/bash")
        // Homebrew shells are usually absent from /etc/shells but are still shells.
        let fish = StartCommand(executable: "/opt/homebrew/bin/fish", arguments: [])
        #expect(fish.isLoginShell)
        #expect(fish.shellEnvironment == "/opt/homebrew/bin/fish")
        let program = StartCommand(executable: "/usr/bin/top", arguments: [])
        #expect(!program.isLoginShell)
        #expect(program.shellEnvironment == StartCommand.loginShell)
    }
}
