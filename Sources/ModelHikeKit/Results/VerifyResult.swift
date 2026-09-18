import Foundation

public struct VerifyPropertyResult: Codable, Sendable, Equatable {
    public let name: String
    public let found: Bool

    public init(name: String, found: Bool) {
        self.name = name
        self.found = found
    }
}

public struct VerifyMethodResult: Codable, Sendable, Equatable {
    public let name: String
    public let found: Bool

    public init(name: String, found: Bool) {
        self.name = name
        self.found = found
    }
}

public struct VerifyEntityResult: Codable, Sendable, Equatable {
    public let name: String
    public let found: Bool
    public let matchedFiles: [String]
    public let properties: [VerifyPropertyResult]
    public let methods: [VerifyMethodResult]
    public let propertyMatchRate: Double
    public let methodMatchRate: Double

    public init(
        name: String,
        found: Bool,
        matchedFiles: [String],
        properties: [VerifyPropertyResult],
        methods: [VerifyMethodResult]
    ) {
        self.name = name
        self.found = found
        self.matchedFiles = matchedFiles
        self.properties = properties
        self.methods = methods
        self.propertyMatchRate = Self.rate(properties.map(\.found))
        self.methodMatchRate = Self.rate(methods.map(\.found))
    }

    private static func rate(_ flags: [Bool]) -> Double {
        guard !flags.isEmpty else { return 1.0 }
        let matched = flags.filter { $0 }.count
        return Double(matched) / Double(flags.count)
    }
}

public enum VerifyConfidence: String, Codable, Sendable {
    case high = "HIGH"
    case medium = "MEDIUM"
    case low = "LOW"
}

public struct VerifySummary: Codable, Sendable, Equatable {
    public let entityCount: Int
    public let entitiesMatched: Int
    public let propertyCount: Int
    public let propertiesMatched: Int
    public let methodCount: Int
    public let methodsMatched: Int
    public let structuralMatchRate: Double
    public let confidence: VerifyConfidence

    public init(entities: [VerifyEntityResult]) {
        entityCount = entities.count
        entitiesMatched = entities.filter(\.found).count

        let allProperties = entities.flatMap(\.properties)
        propertyCount = allProperties.count
        propertiesMatched = allProperties.filter(\.found).count

        let allMethods = entities.flatMap(\.methods)
        methodCount = allMethods.count
        methodsMatched = allMethods.filter(\.found).count

        let totalItems = entityCount + propertyCount + methodCount
        let totalMatched = entitiesMatched + propertiesMatched + methodsMatched
        structuralMatchRate = totalItems == 0 ? 1.0 : Double(totalMatched) / Double(totalItems)

        if structuralMatchRate >= 0.95 {
            confidence = .high
        } else if structuralMatchRate >= 0.75 {
            confidence = .medium
        } else {
            confidence = .low
        }
    }
}

public struct VerifyResult: Codable, Sendable, Equatable {
    public let entities: [VerifyEntityResult]
    public let summary: VerifySummary
    public let diagnostics: [Diagnostic]

    public init(entities: [VerifyEntityResult], diagnostics: [Diagnostic]) {
        self.entities = entities
        self.summary = VerifySummary(entities: entities)
        self.diagnostics = diagnostics
    }
}
