import Foundation
import Testing
@testable import ModelHikeKit

@Test
func verifyMatchesEntitiesPropertiesAndMethodsInGeneratedCode() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let entityFile = tempDir.appendingPathComponent("subscription.entity.ts")
    try """
    export class Subscription {
      _id: string;
      name: string;

      activate(): void {}
    }
    """.write(to: entityFile, atomically: true, encoding: .utf8)

    let engine = ModelHikeEngine()
    let result = try await engine.verify(
        .content(
            """
            ===
            APIs
            ====
            + Billing

            === Billing ===

            Subscription
            ============
            * _id: String
            * name: String

            activate() : Void
            -----------------
            |> return
            ---
            """
        ),
        generatedPath: tempDir.path
    )

    #expect(result.entities.count == 1)
    let subscription = try #require(result.entities.first)
    #expect(subscription.found == true)
    #expect(subscription.name == "Subscription")

    let nameProperty = subscription.properties.first { $0.name == "name" }
    #expect(nameProperty?.found == true)

    let activateMethod = subscription.methods.first { $0.name == "activate" }
    #expect(activateMethod?.found == true)

    #expect(result.summary.confidence == .high)
}

@Test
func verifyFlagsMissingEntityAsLowConfidence() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    // Generated output has nothing related to the model.
    let unrelatedFile = tempDir.appendingPathComponent("readme.md")
    try "Nothing to see here.".write(to: unrelatedFile, atomically: true, encoding: .utf8)

    let engine = ModelHikeEngine()
    let result = try await engine.verify(
        .content(
            """
            ===
            APIs
            ====
            + Billing

            === Billing ===

            Subscription
            ============
            * _id: String
            * name: String
            """
        ),
        generatedPath: tempDir.path
    )

    let subscription = try #require(result.entities.first)
    #expect(subscription.found == false)
    #expect(result.summary.confidence == .low)
}
