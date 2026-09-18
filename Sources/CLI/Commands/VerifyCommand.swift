import ArgumentParser
import Foundation
import ModelHikeKit

struct VerifyCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify",
        abstract: "Verify that generated code structurally reflects a .modelhike model (entities, properties, methods)."
    )

    @Option(name: .long, help: "Model input: file path, directory, or '-' for stdin.")
    var input: String?

    @Option(name: .long, help: "Path to the generated code to verify against the model.")
    var generated: String

    @Option(name: .long, help: "Output format.")
    var format: OutputFormat = .human

    mutating func run() async throws {
        let output: String
        let code: ToolExitCode

        do {
            let modelInput = try InputResolver.resolve(input: input)
            let engine = ModelHikeEngine()
            let result = try await engine.verify(modelInput, generatedPath: generated)
            output = try OutputFormatter.format(result, as: format)
            code = exitCode(for: result)
        } catch {
            print(CommandSupport.errorOutput(for: error))
            throw ToolExitCode.parseFailure.commandExitCode
        }

        print(output)
        if code != .success {
            throw code.commandExitCode
        }
    }

    private func exitCode(for result: VerifyResult) -> ToolExitCode {
        if CommandSupport.exitCode(for: result.diagnostics) == .validationErrors {
            return .validationErrors
        }
        switch result.summary.confidence {
        case .high:
            return .success
        case .medium:
            return .validationWarnings
        case .low:
            return .validationErrors
        }
    }
}
