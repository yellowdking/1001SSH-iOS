import CoreGraphics
import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Ssh1001

final class SkinThemeTests: XCTestCase {

    @MainActor
    private func makeSkinCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-skin-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let suiteName = "ssh1001.xctest.skin.\(tag).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            AgPalette.setCurrentSkinValue(.obsidian)
            defaults.removePersistentDomain(forName: suiteName)
            try? fm.removeItem(at: rootDir)
        }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-skin-\(tag)",
            appVersion: "2.10.0",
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
    func testDualObsidianAndDaylightSkinMetadata() {
        defer { AgPalette.applySkin(.obsidian) }

        XCTAssertEqual(SettingsStore.fallbackVersion, "2.10.0")
        XCTAssertEqual(SettingsStore.buildNumber, 21000)

        XCTAssertEqual(AgSkin.allCases, [.obsidian, .daylight])
        XCTAssertEqual(AgSkin.allCases.map(\.rawValue), ["obsidian", "daylight"])
        XCTAssertEqual(AgSkin.allCases.map(\.label), ["暗夜", "浅色"])
        XCTAssertFalse(AgSkin.obsidian.isLight)
        XCTAssertTrue(AgSkin.daylight.isLight)

        XCTAssertEqual(AgSkin.from(nil), .obsidian)
        XCTAssertEqual(AgSkin.from(""), .obsidian)
        XCTAssertEqual(AgSkin.from("dark"), .obsidian)
        XCTAssertEqual(AgSkin.from("jade_ice"), .obsidian)
        XCTAssertEqual(AgSkin.from("apple_glass"), .obsidian)
        XCTAssertEqual(AgSkin.from("obsidian"), .obsidian)
        XCTAssertEqual(AgSkin.from("daylight"), .daylight)
        XCTAssertEqual(AgSkin.from("light"), .daylight)

        let legacyJSON = #"{"theme":"jade_ice","terminalFontSize":14}"#
        let decoded = try? JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded?.theme, "obsidian")

        let brandView = AgBrandIcon(size: 32)
        XCTAssertEqual(brandView.size, 32)
    }

    @MainActor
    func testAgPaletteDualBarAppearance() {
        defer { AgPalette.applySkin(.obsidian) }

        AgPalette.applySkin(.obsidian)
        XCTAssertEqual(AgPalette.currentSkin, .obsidian)
        XCTAssertEqual(AgPalette.uiBg, UIColor(red: 0x0D / 255.0, green: 0x11 / 255.0, blue: 0x17 / 255.0, alpha: 1.0))
        XCTAssertEqual(AgPalette.uiIndigo, UIColor(red: 0x5B / 255.0, green: 0x7C / 255.0, blue: 0xFA / 255.0, alpha: 1.0))

        AgPalette.applySkin(.daylight)
        XCTAssertEqual(AgPalette.currentSkin, .daylight)
        XCTAssertEqual(AgPalette.uiBg, UIColor(red: 0xF8 / 255.0, green: 0xFA / 255.0, blue: 0xFC / 255.0, alpha: 1.0))
        XCTAssertEqual(AgPalette.uiIndigo, UIColor(red: 0x3B / 255.0, green: 0x63 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0))

        let (nav, tab) = AgPalette.buildBarAppearances(for: .daylight)
        XCTAssertNil(nav.backgroundEffect)
        XCTAssertNil(tab.backgroundEffect)
        XCTAssertEqual(tab.stackedLayoutAppearance.selected.iconColor, AgPalette.uiIndigo)
    }

    @MainActor
    func testDualTerminalColorsContrastAndOpaqueCanvas() {
        defer { AgPalette.applySkin(.obsidian) }

        for skin in AgSkin.allCases {
            AgPalette.applySkin(skin)
            let bg = TerminalColors.defaultBG(for: skin)
            let fg = TerminalColors.defaultFG(for: skin)
            XCTAssertGreaterThan(contrastRatio(bg, fg), 9.0)

            for ansiIdx in 1...6 {
                let ansiColor = TerminalColors.ansi256(ansiIdx, skin: skin)
                XCTAssertGreaterThan(contrastRatio(bg, ansiColor), 3.0)
            }

            let canvas = TerminalCanvasUIView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
            XCTAssertEqual(canvas.keyboardAppearance, skin.isLight ? .light : .dark)
            XCTAssertTrue(canvas.isOpaque)
        }

        AgPalette.applySkin(.obsidian)
        let buffer = TerminalBuffer(initialCols: 20, initialRows: 4)
        let parser = AnsiParser(buffer: buffer)
        parser.feed("hello\u{1B}[7mR\u{1B}[0m")

        let cell = buffer.snapshot().lines[0][0]
        let inv = buffer.snapshot().lines[0][5]
        XCTAssertEqual(cell.effectiveFG, 0xFFE6EDF7)
        XCTAssertEqual(cell.effectiveBG, 0xFF0D1117)
        XCTAssertEqual(inv.effectiveFG, 0xFF0D1117)
        XCTAssertEqual(inv.effectiveBG, 0xFFE6EDF7)
    }

    @MainActor
    func testAppSettingsDualThemePersistenceAndLegacyFallback() async throws {
        let app = try await makeSkinCoordinator(tag: "theme", keyByte: "e4")

        let legacyJSON = #"{"autocompleteEnabled":true,"terminalFontSize":16}"#
        let legacyDecoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(legacyDecoded.theme, "obsidian")
        XCTAssertEqual(legacyDecoded.terminalFontSize, 16)

        var next = app.settings.settings
        next.theme = AgSkin.daylight.rawValue
        await app.settings.updateSettings(next)

        XCTAssertEqual(app.settings.settings.theme, "daylight")
        XCTAssertEqual(app.settings.activeSkin, .daylight)
        XCTAssertEqual(AgPalette.currentSkin, .daylight)

        let fetched: AppSettings = try await app.core.callEmpty("getSettings")
        XCTAssertEqual(fetched.theme, "daylight")
    }
}
