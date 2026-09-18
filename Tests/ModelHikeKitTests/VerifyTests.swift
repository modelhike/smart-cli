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

@Test
func verifyMatchesMultiWordDisplayNamesAgainstNormalizedIdentifiers() async throws {
    // Regression test: generated code uses the parser's normalized identifiers
    // ("BookCopy", "fullName"), not the human-friendly displayName typed in the DSL
    // ("Book Copy", "full Name"). Single-word fixtures elsewhere in this file can't
    // catch a name/displayName mixup since the two forms are identical for them.
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let entityFile = tempDir.appendingPathComponent("book-copy.entity.ts")
    try """
    export class BookCopy {
      id: string;
      fullName: string;

      activateCopy(): void {}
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

            Book Copy
            =========
            * id: String
            * full Name: String

            activate Copy() : Void
            -----------------------
            |> return
            ---
            """
        ),
        generatedPath: tempDir.path
    )

    let bookCopy = try #require(result.entities.first)
    #expect(bookCopy.found == true)

    let fullNameProperty = bookCopy.properties.first { $0.name == "fullName" }
    #expect(fullNameProperty?.found == true)

    let activateMethod = bookCopy.methods.first { $0.name == "activateCopy" }
    #expect(activateMethod?.found == true)

    #expect(result.summary.confidence == .high)
}
