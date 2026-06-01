//
//  XCStrings.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import Foundation

struct XCStrings: Codable {
    var sourceLanguage: String
    var strings: [String: XCStringEntry]
    var version: String
}

struct XCStringEntry: Codable {
    var comment: String?
    var extractionState: String? // "manual", "stale", "migrated"
    var localizations: [String: XCLocalization]?
}

struct XCLocalization: Codable {
    var stringUnit: XCStringUnit?
    var variations: XCVariations?
}

struct XCStringUnit: Codable {
    var state: String? // "translated", "needs_review"
    var value: String
}

struct XCVariations: Codable {
    var plural: XCPluralVariations?
    var device: XCDeviceVariations?
}

struct XCPluralVariations: Codable {
    var zero: XCVariationEntry?
    var one: XCVariationEntry?
    var two: XCVariationEntry?
    var few: XCVariationEntry?
    var many: XCVariationEntry?
    var other: XCVariationEntry?
}

struct XCDeviceVariations: Codable {
    var iphone: XCVariationEntry?
    var ipad: XCVariationEntry?
    var mac: XCVariationEntry?
    var other: XCVariationEntry?
}

struct XCVariationEntry: Codable {
    var stringUnit: XCStringUnit
}
