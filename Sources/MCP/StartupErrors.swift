import Foundation

/// Structured stderr errors emitted by `modelhike-mcp` before (or during) the
/// MCP handshake, so AI agents and the bundled `modelhike-install-check`
/// Cursor skill can route on stable error codes instead of parsing English.
///
/// All errors are written to **stderr** as a single JSON object on its own
/// line, then the process exits with the corresponding `ExitCode`.
///
/// Format:
/// ```json
/// {
///   "error": {
///     "code": "version_mismatch",
///     "message": "modelhike-mcp 0.9.0 installed; this client requires >=1.0.0",
///     "installed_version": "0.9.0",
///     "required_version": ">=1.0.0",
///     "fix": {
///       "macos_linux": "brew upgrade modelhike",
///       "windows": "scoop update modelhike",
///       "linux_curl": "curl -fsSL https://raw.githubusercontent.com/modelhike/modelhike/main/scripts/install.sh | sh"
///     }
///   }
/// }
/// ```
public enum StartupError: Error {
    case versionMismatch(installed: String, required: String)
    case corruptedInstall(detail: String)
    case permissionDenied(detail: String)

    public var code: String {
        switch self {
        case .versionMismatch:    return "version_mismatch"
        case .corruptedInstall:   return "corrupted_install"
        case .permissionDenied:   return "permission_denied"
        }
    }

    public var message: String {
        switch self {
        case .versionMismatch(let installed, let required):
            return "modelhike-mcp \(installed) installed; this client requires \(required)"
        case .corruptedInstall(let detail):
            return "modelhike-mcp install is corrupted: \(detail)"
        case .permissionDenied(let detail):
            return "modelhike-mcp permission denied: \(detail)"
        }
    }

    public var exitCode: Int32 {
        switch self {
        case .versionMismatch:    return 4
        case .corruptedInstall:   return 5
        case .permissionDenied:   return 6
        }
    }
}

public enum StartupErrorEmitter {
    /// Encode the error as JSON, write to stderr followed by a newline, and
    /// terminate the process with the matching exit code. Never returns.
    public static func emitAndExit(_ error: StartupError) -> Never {
        let payload: [String: Any] = [
            "error": [
                "code": error.code,
                "message": error.message,
                "installed_version": Self.installedVersion(error),
                "required_version": Self.requiredVersion(error),
                "fix": [
                    "macos_linux": fixCommandMacosLinux(error),
                    "windows": fixCommandWindows(error),
                    "linux_curl": fixCommandLinuxCurl(error),
                ],
            ],
        ]

        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let line = String(data: data, encoding: .utf8) {
            FileHandle.standardError.write(Data((line + "\n").utf8))
        } else {
            // JSON encoding should never fail for a static dictionary, but
            // guarantee a useful message even in that pathological case.
            FileHandle.standardError.write(Data("{\"error\":{\"code\":\"\(error.code)\",\"message\":\"\(error.message)\"}}\n".utf8))
        }

        exit(error.exitCode)
    }

    private static func installedVersion(_ error: StartupError) -> String {
        switch error {
        case .versionMismatch(let installed, _): return installed
        default: return ModelHikeMCPVersion.current
        }
    }

    private static func requiredVersion(_ error: StartupError) -> String {
        switch error {
        case .versionMismatch(_, let required): return required
        default: return ""
        }
    }

    private static func fixCommandMacosLinux(_ error: StartupError) -> String {
        switch error {
        case .versionMismatch:   return "brew upgrade modelhike"
        case .corruptedInstall:  return "brew reinstall modelhike"
        case .permissionDenied:  return "chmod +x \"$(command -v modelhike-mcp)\""
        }
    }

    private static func fixCommandWindows(_ error: StartupError) -> String {
        switch error {
        case .versionMismatch:   return "scoop update modelhike"
        case .corruptedInstall:  return "scoop uninstall modelhike && scoop install modelhike"
        case .permissionDenied:  return "Right-click the binary → Properties → Unblock"
        }
    }

    private static func fixCommandLinuxCurl(_ error: StartupError) -> String {
        let installer = "curl -fsSL https://raw.githubusercontent.com/modelhike/modelhike/main/scripts/install.sh | sh"
        switch error {
        case .versionMismatch:   return installer
        case .corruptedInstall:  return installer
        case .permissionDenied:  return "chmod +x \"$(command -v modelhike-mcp)\""
        }
    }
}

/// The current modelhike-mcp version. Bump on every release.
public enum ModelHikeMCPVersion {
    public static let current: String = "1.0.0"
}

/// SemVer constraint matcher narrow enough for `>=X.Y.Z` and `=X.Y.Z`.
/// Returns true when `installed` satisfies `constraint`.
public enum SemVerConstraint {
    public static func satisfies(installed: String, constraint: String) -> Bool {
        let trimmed = constraint.trimmingCharacters(in: .whitespaces)
        let (op, target): (String, String) = {
            if trimmed.hasPrefix(">=") { return (">=", String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)) }
            if trimmed.hasPrefix("=")  { return ("=",  String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)) }
            return (">=", trimmed)
        }()
        guard let lhs = parse(installed), let rhs = parse(target) else { return false }
        switch op {
        case ">=": return compare(lhs, rhs) >= 0
        case "=":  return compare(lhs, rhs) == 0
        default:   return false
        }
    }

    private static func parse(_ s: String) -> [Int]? {
        let parts = s.split(separator: ".").map { String($0) }
        guard parts.count == 3, let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2]) else {
            return nil
        }
        return [a, b, c]
    }

    private static func compare(_ a: [Int], _ b: [Int]) -> Int {
        for i in 0..<3 {
            if a[i] < b[i] { return -1 }
            if a[i] > b[i] { return 1 }
        }
        return 0
    }
}
