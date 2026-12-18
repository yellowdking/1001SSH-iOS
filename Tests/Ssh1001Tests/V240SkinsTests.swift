import CoreGraphics
import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Ssh1001

final class V240SkinsTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-v240-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let suiteName = "ssh1001.xctest.v240.\(tag).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            AgPalette.setCurrentSkinValue(.jadeIce)
            defaults.removePersistentDomain(forName: suiteName)
            try? fm.removeItem(at: rootDir)
        }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-v240-\(tag)",
            appVersion: "2.7.10",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator(defaults: defaults)
        app.lock.lockState = state
        return app
    }

    private func relativeLuminance(_ argb: UInt32) -> Double {
        let c = TerminalColors.components(argb)
        func linearize(_ v: CGFloat) -> Double {
            let x = Double(v)
            return x <= 0.03928 ? (x / 12.92) : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(c.r) + 0.7152 * linearize(c.g) + 0.0722 * linearize(c.b)
    }

    private func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
        let l1 = relativeLuminance(a)
        let l2 = relativeLuminance(b)
        let hi = max(l1, l2)
        let lo = min(l1, l2)
        return (hi + 0.05) / (lo + 0.05)
    }

    @MainActor
    func testVersion278AndUnifiedJadeIceSkinMetadata() {
        defer { AgPalette.applySkin(.jadeIce) }

        XCTAssertEqual(SettingsStore.fallbackVersion, "2.7.10")
        XCTAssertEqual(SettingsStore.buildNumber, 20710)

        XCTAssertEqual(AgSkin.allCases, [.jadeIce])
        XCTAssertEqual(AgSkin.allCases.map(\.rawValue), ["jade_ice"])
        XCTAssertEqual(AgSkin.allCases.map(\.label), ["如玉似冰"])
        XCTAssertTrue(AgSkin.jadeIce.isLight)

        let swatches = AgSkin.jadeIce.swatchColors
        XCTAssertNotEqual(swatches.bg, swatches.primary)
        XCTAssertNotEqual(swatches.primary, swatches.accent)

        // All legacy / unknown skin identifiers normalize cleanly to .jadeIce
        XCTAssertEqual(AgSkin.from(nil), .jadeIce)
        XCTAssertEqual(AgSkin.from(""), .jadeIce)
        XCTAssertEqual(AgSkin.from("dark"), .jadeIce)
        XCTAssertEqual(AgSkin.from("minimal_light"), .jadeIce)
        XCTAssertEqual(AgSkin.from("apple_glass"), .jadeIce)
        XCTAssertEqual(AgSkin.from("jade_ice"), .jadeIce)

        let legacyJSON = #"{"theme":"dark","terminalFontSize":14}"#
        let decoded = try? JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded?.theme, "jade_ice")

        let brandView = AgBrandIcon(size: 32)
        XCTAssertEqual(brandView.size, 32)
    }

    @MainActor
    func testAgPaletteJadeIceBarAppearance() {
        AgPalette.applySkin(.jadeIce)
        XCTAssertEqual(AgPalette.currentSkin, .jadeIce)
        XCTAssertEqual(AgPalette.uiBg, UIColor(red: 0xC6 / 255.0, green: 0xD0 / 255.0, blue: 0xD2 / 255.0, alpha: 1.0))
        XCTAssertEqual(AgPalette.uiIndigo, UIColor(red: 0x1A / 255.0, green: 0x6E / 255.0, blue: 0x72 / 255.0, alpha: 1.0))
        XCTAssertEqual(AgPalette.uiCyan, UIColor(red: 0x1E / 255.0, green: 0x5C / 255.0, blue: 0x8A / 255.0, alpha: 1.0))
        XCTAssertEqual(AgPalette.uiTextPrimary, UIColor(red: 0x13 / 255.0, green: 0x20 / 255.0, blue: 0x24 / 255.0, alpha: 1.0))

        let (nav, tab) = AgPalette.buildBarAppearances(for: .jadeIce)
        XCTAssertNil(nav.backgroundEffect)
        XCTAssertNil(tab.backgroundEffect)
        XCTAssertEqual(tab.stackedLayoutAppearance.selected.iconColor, AgPalette.uiIndigo)
    }

    @MainActor
    func testJadeIceTerminalColorsContrastAndOpaqueCanvas() {
        AgPalette.applySkin(.jadeIce)

        XCTAssertEqual(TerminalColors.defaultBG(for: .jadeIce), 0xFFCCD5D7)
        XCTAssertEqual(TerminalColors.defaultFG(for: .jadeIce), 0xFF132024)
        XCTAssertEqual(TerminalColors.cursorColor(for: .jadeIce), 0xE61A6E72)
        XCTAssertEqual(TerminalColors.selectionTint(for: .jadeIce), 0xFF1A6E72)
        XCTAssertEqual(TerminalColors.ansi256(0, skin: .jadeIce), 0xFF132024)
        XCTAssertEqual(TerminalColors.ansi256(1, skin: .jadeIce), 0xFFA61B29)
        XCTAssertEqual(TerminalColors.ansi256(2, skin: .jadeIce), 0xFF0F6349)
        XCTAssertEqual(TerminalColors.ansi256(4, skin: .jadeIce), 0xFF1B4E8A)
        XCTAssertEqual(TerminalColors.ansi256(6, skin: .jadeIce), 0xFF115B69)
        XCTAssertEqual(TerminalColors.ansi256(15, skin: .jadeIce), 0xFF0B1518)

        let bg = TerminalColors.defaultBG(for: .jadeIce)
        let fg = TerminalColors.defaultFG(for: .jadeIce)
        XCTAssertGreaterThan(contrastRatio(bg, fg), 9.0)

        for ansiIdx in 1...6 {
            let ansiColor = TerminalColors.ansi256(ansiIdx, skin: .jadeIce)
            XCTAssertGreaterThan(contrastRatio(bg, ansiColor), 3.0)
        }

        for pastelIdx in [114, 117, 203, 221, 231] {
            let adapted = TerminalColors.ansi256(pastelIdx, skin: .jadeIce)
            XCTAssertGreaterThan(contrastRatio(bg, adapted), 2.6)
        }

        let buffer = TerminalBuffer(initialCols: 20, initialRows: 4)
        let parser = AnsiParser(buffer: buffer)
        parser.feed("hello\u{1B}[7mR\u{1B}[0m")

        let cell = buffer.snapshot().lines[0][0]
        let inv = buffer.snapshot().lines[0][5]
        XCTAssertEqual(cell.effectiveFG, 0xFF132024)
        XCTAssertEqual(cell.effectiveBG, 0xFFCCD5D7)
        XCTAssertEqual(inv.effectiveFG, 0xFFCCD5D7)
        XCTAssertEqual(inv.effectiveBG, 0xFF132024)

        let canvas = TerminalCanvasUIView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        XCTAssertEqual(canvas.keyboardAppearance, .light)
        XCTAssertTrue(canvas.isOpaque)
    }

    @MainActor
    func testAppSettingsJadeIcePersistenceAndLegacyFallback() async throws {
        let app = try await makeCoordinator(tag: "theme", keyByte: "e4")

        let legacyJSON = #"{"autocompleteEnabled":true,"terminalFontSize":16}"#
        let legacyDecoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(legacyDecoded.theme, "jade_ice")
        XCTAssertEqual(legacyDecoded.terminalFontSize, 16)

        var next = app.settings.settings
        next.theme = AgSkin.jadeIce.rawValue
        await app.settings.updateSettings(next)

        XCTAssertEqual(app.settings.settings.theme, "jade_ice")
        XCTAssertEqual(app.settings.activeSkin, .jadeIce)
        XCTAssertEqual(AgPalette.currentSkin, .jadeIce)

        let fetched: AppSettings = try await app.core.callEmpty("getSettings")
        XCTAssertEqual(fetched.theme, "jade_ice")
    }
}
