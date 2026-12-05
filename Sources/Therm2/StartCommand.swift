import Foundation

/// The program a new session runs, parsed from the "Shell or command" preference.
struct StartCommand: Equatable {
    let executable: String
    let arguments: [String]

    /// A bare shell starts as a login shell and becomes `$SHELL`; other programs,
    /// and shells given arguments, run exactly as written.
    var isLoginShell: Bool { arguments.isEmpty && isShell }
    var shellEnvironment: String { isShell ? executable : Self.loginShell }
    /// An idle shell can be closed without asking; any other program is running work.
    var isShell: Bool { Self.isShell(executable) }

    init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }

    /// Fails for unbalanced quotes, an empty line, or a program that cannot be found.
    init?(_ line: String, path: String = searchPath) {
        guard let words = Self.words(line), let name = words.first,
              let executable = Self.resolve(name, path: path) else { return nil }
        self.init(executable: executable, arguments: Array(words.dropFirst()))
    }

    /// Apps launched from the Dock get a minimal PATH, so also look where Homebrew installs.
    /// Replaced only by tests, which run serially.
    nonisolated(unsafe) static var extraPath = "/opt/homebrew/bin:/usr/local/bin"

    /// Used both to find the program and as its PATH, so what resolves here can also
    /// find its own interpreter, such as a Homebrew script starting with `#!/usr/bin/env node`.
    static var searchPath: String {
        let inherited = ProcessInfo.processInfo.environment["PATH"] ?? ""
        var seen = Set<Substring>()
        return [inherited, extraPath, LaunchCommand.defaultPath].flatMap { $0.split(separator: ":") }
            .filter { seen.insert($0).inserted }.joined(separator: ":")
    }

    static var loginShell: String {
        if let entry = getpwuid(getuid()), let value = entry.pointee.pw_shell {
            let path = String(cString: value)
            if isExecutable(path) { return path }
        }
        return "/bin/zsh"
    }

    /// Splits like a shell: whitespace separates words, quotes group, backslash escapes.
    /// Inside double quotes a backslash only escapes `"`, `\`, `$` and `` ` ``, as in Bash.
    /// Nothing is expanded except a leading `~` in the program name.
    static func words(_ line: String) -> [String]? {
        var words: [String] = []
        var word = ""
        var inWord = false
        var quote: Character?
        var escaped = false
        for character in line {
            if escaped {
                if quote == "\"", !"\"\\$`".contains(character) { word.append("\\") }
                word.append(character)
                escaped = false
            } else if character == "\\", quote != "'" {
                escaped = true
                inWord = true
            } else if let open = quote {
                if character == open { quote = nil } else { word.append(character) }
            } else if character == "'" || character == "\"" {
                quote = character
                inWord = true
            } else if character.isWhitespace {
                if inWord { words.append(word) }
                word = ""
                inWord = false
            } else {
                word.append(character)
                inWord = true
            }
        }
        guard quote == nil, !escaped else { return nil }
        if inWord { words.append(word) }
        return words.isEmpty ? nil : words
    }

    private static func resolve(_ name: String, path: String) -> String? {
        let name = (name as NSString).expandingTildeInPath
        if name.contains("/") { return name.hasPrefix("/") && isExecutable(name) ? name : nil }
        return path.split(separator: ":").lazy.map { "\($0)/\(name)" }.first(where: isExecutable)
    }

    private static func isExecutable(_ path: String) -> Bool {
        var directory: ObjCBool = false
        return !path.isEmpty && FileManager.default.fileExists(atPath: path, isDirectory: &directory)
            && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
    }

    /// Homebrew shells are often missing from /etc/shells, so common names count too.
    private static func isShell(_ executable: String) -> Bool {
        let names: Set = ["sh", "bash", "zsh", "fish", "dash", "ksh", "csh", "tcsh", "nu", "elvish", "xonsh", "pwsh"]
        if names.contains(URL(fileURLWithPath: executable).lastPathComponent) { return true }
        let listed = (try? String(contentsOfFile: "/etc/shells", encoding: .utf8)) ?? ""
        return listed.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == executable }
    }
}
