// DefaultHostsTests.swift
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import XCTest
@testable import LiquidTermCore

final class DefaultHostsTests: XCTestCase {
    func testDefaultHostsJSONIsValidJSON() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "default-hosts", withExtension: "json"))
        let data = try Data(contentsOf: url)
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }
}
