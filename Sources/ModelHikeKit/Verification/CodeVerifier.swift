import Foundation

/// Verifies that generated code structurally reflects a `.modelhike` model: every entity,
/// property, and method in the model should have a corresponding identifier in the generated
/// source tree. This is a heuristic, language-agnostic identifier search (not an AST diff),
/// intended as a fast confidence signal rather than a proof of semantic equivalence.
enum CodeVerifier {
    struct SourceFile: Sendable {
        let path: String
        let content: String
    }

    /// Directory names skipped while walking generated output (build artifacts, dependency
    /// caches, and VCS metadata carry no model-relevant identifiers and are often huge).
    private static let excludedDirectories: Set<String> = [
        ".git", ".build", ".swiftpm", "node_modules", "dist", "build",
        "target", "out", ".next", ".turbo", "coverage", ".venv", "__pycache__",
    ]

    /// Skip binary/asset extensions; everything else is read as text best-effort.
    private static let excludedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "svg", "ico", "woff", "woff2", "ttf", "eot",
        "pdf", "zip", "tar", "gz", "lock", "map",
    ]

    private static let maxFileBytes = 2_000_000

    static func loadSourceFiles(at rootPath: String) throws -> [SourceFile] {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: rootPath, isDirectory: &isDirectory) else {
            throw CodeVerifierError.pathNotFound(rootPath)
        }

        let rootURL = URL(fileURLWithPath: rootPath)

        guard isDirectory.boolValue else {
            let content = (try? String(contentsOf: rootURL, encoding: .utf8)) ?? ""
            return [SourceFile(path: rootURL.lastPathComponent, content: content)]
        }

        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var files: [SourceFile] = []
        for case let fileURL as URL in enumerator {
            let resourceValues = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            if resourceValues?.isDirectory == true {
                if excludedDirectories.contains(fileURL.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }

            if excludedDirectories.contains(where: { fileURL.pathComponents.contains($0) }) {
                continue
            }

            let ext = fileURL.pathExtension.lowercased()
            if excludedExtensions.contains(ext) {
                continue
            }

            if let size = resourceValues?.fileSize, size > maxFileBytes {
                continue
            }

            guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
                continue
            }

            let relativePath = relativePath(of: fileURL, from: rootURL)
            files.append(SourceFile(path: relativePath, content: content))
        }

        return files.sorted { $0.path < $1.path }
    }

    static func verifyEntities(_ entities: [(name: String, properties: [String], methods: [String])], against files: [SourceFile]) -> [VerifyEntityResult] {
        entities.map { entity in
            let matchedFiles = files.filter { matches(identifier: entity.name, in: $0) }
            let scopeFiles = matchedFiles.isEmpty ? files : matchedFiles
            let found = !matchedFiles.isEmpty

            let properties = entity.properties.map { property in
                VerifyPropertyResult(
                    name: property,
                    found: found && scopeFiles.contains { matches(identifier: property, in: $0) }
                )
            }

            let methods = entity.methods.map { method in
                VerifyMethodResult(
                    name: method,
                    found: found && scopeFiles.contains { matches(identifier: method, in: $0) }
                )
            }

            return VerifyEntityResult(
                name: entity.name,
                found: found,
                matchedFiles: matchedFiles.map(\.path),
                properties: properties,
                methods: methods
            )
        }
    }

    /// Whole-word (identifier-boundary) search: matches `identifier` in file content, or as a
    /// substring of the filename in kebab-case/snake_case/PascalCase form.
    private static func matches(identifier: String, in file: SourceFile) -> Bool {
        guard !identifier.isEmpty else { return false }

        if wordBoundaryMatch(identifier, in: file.content) {
            return true
        }

        let baseName = (file.path as NSString).lastPathComponent
        for variant in filenameVariants(of: identifier) {
            if baseName.localizedCaseInsensitiveContains(variant) {
                return true
            }
        }

        return false
    }

    private static func wordBoundaryMatch(_ identifier: String, in content: String) -> Bool {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: identifier))\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return content.contains(identifier)
        }
        let range = NSRange(content.startIndex..<content.endIndex, in: content)
        return regex.firstMatch(in: content, range: range) != nil
    }

    private static func filenameVariants(of identifier: String) -> [String] {
        let words = splitWords(identifier)
        guard !words.isEmpty else { return [identifier] }
        let kebab = words.map { $0.lowercased() }.joined(separator: "-")
        let snake = words.map { $0.lowercased() }.joined(separator: "_")
        return [kebab, snake]
    }

    private static func splitWords(_ identifier: String) -> [String] {
        var words: [String] = []
        var current = ""
        for char in identifier {
            if char == "_" || char == "-" {
                if !current.isEmpty { words.append(current); current = "" }
            } else if char.isUppercase, !current.isEmpty {
                words.append(current)
                current = String(char)
            } else {
                current.append(char)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    private static func relativePath(of fileURL: URL, from rootURL: URL) -> String {
        let rootComponents = rootURL.standardizedFileURL.pathComponents
        let fileComponents = fileURL.standardizedFileURL.pathComponents
        guard fileComponents.count > rootComponents.count else {
            return fileURL.lastPathComponent
        }
        return fileComponents[rootComponents.count...].joined(separator: "/")
    }
}

enum CodeVerifierError: LocalizedError {
    case pathNotFound(String)

    var errorDescription: String? {
        switch self {
        case .pathNotFound(let path):
            return "Path was not found: \(path)"
        }
    }
}
