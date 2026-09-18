import Foundation
import MCP
import ModelHikeKit

@main
struct ModelHikeMCPServer {
    static func main() async throws {
        let configuration = ServerConfiguration(arguments: CommandLine.arguments)

        try checkVersionRequirement(configuration.requiredVersion)

        let engine = ModelHikeEngine(blueprintsPath: configuration.blueprintsPath)

        let server = Server(
            name: "modelhike",
            version: ModelHikeMCPVersion.current,
            capabilities: .init(
                tools: .init(listChanged: false)
            )
        )

        await server.withMethodHandler(ListTools.self) { _ in
            .init(tools: ToolDefinitions.all)
        }

        await server.withMethodHandler(CallTool.self) { params in
            try await ToolRouter.handle(params, engine: engine)
        }

        let transport = StdioTransport()
        try await server.start(transport: transport)
        await server.waitUntilCompleted()
    }

    /// Validate that this binary satisfies the version constraint passed by
    /// the client (Cursor plugin's mcp.json). On mismatch, emit the
    /// structured stderr error and exit non-zero. Cursor surfaces the JSON
    /// to the agent, and the bundled `modelhike-install-check` skill routes
    /// on the `error.code` field.
    private static func checkVersionRequirement(_ constraint: String?) throws {
        guard let constraint = constraint, !constraint.isEmpty else { return }
        if !SemVerConstraint.satisfies(installed: ModelHikeMCPVersion.current, constraint: constraint) {
            StartupErrorEmitter.emitAndExit(
                .versionMismatch(installed: ModelHikeMCPVersion.current, required: constraint)
            )
        }
    }
}

private struct ServerConfiguration {
    let blueprintsPath: String?
    let requiredVersion: String?

    init(arguments: [String]) {
        self.blueprintsPath = Self.parseOption(named: "--blueprints", from: arguments)
            ?? ProcessInfo.processInfo.environment["MODELHIKE_BLUEPRINTS"]
        self.requiredVersion = Self.parseOption(named: "--require-version", from: arguments)
    }

    private static func parseOption(named option: String, from arguments: [String]) -> String? {
        if let index = arguments.firstIndex(of: option), arguments.indices.contains(index + 1) {
            return arguments[index + 1]
        }

        let prefix = option + "="
        if let argument = arguments.first(where: { $0.hasPrefix(prefix) }) {
            return String(argument.dropFirst(prefix.count))
        }

        return nil
    }
}
