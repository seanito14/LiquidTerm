// SettingsStoreTests.swift
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import XCTest
@testable import LiquidTermCore

final class SettingsStoreTests: XCTestCase {
    private func freshStore() -> SettingsStore {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        return SettingsStore(defaults: defaults)
    }

    func testFontSizeClampsToMin() {
        let store = freshStore()
        store.fontSize = 5
        XCTAssertEqual(store.fontSize, 9)
    }

    func testFontSizeClampsToMax() {
        let store = freshStore()
        store.fontSize = 100
        XCTAssertEqual(store.fontSize, 48)
    }

    func testFontSizeAcceptsValid() {
        let store = freshStore()
        store.fontSize = 24
        XCTAssertEqual(store.fontSize, 24)
    }

    func testOpacityClampsLow() {
        let store = freshStore()
        store.backgroundOpacity = 0.1
        XCTAssertEqual(store.backgroundOpacity, 0.55)
    }

    func testOpacityClampsHigh() {
        let store = freshStore()
        store.backgroundOpacity = 1.0
        XCTAssertEqual(store.backgroundOpacity, 0.95)
    }

    func testHostEntryRoundTrips() throws {
        let host = HostEntry(
            name: "Mac mini",
            hostname: "100.103.194.89",
            port: 22,
            user: "z",
            authMethod: .key(privateKeyPath: "~/.ssh/id_ed25519")
        )

        let data = try JSONEncoder().encode(host)
        let decoded = try JSONDecoder().decode(HostEntry.self, from: data)

        XCTAssertEqual(decoded.name, host.name)
        XCTAssertEqual(decoded.hostname, host.hostname)
        XCTAssertEqual(decoded.user, host.user)
    }
}
