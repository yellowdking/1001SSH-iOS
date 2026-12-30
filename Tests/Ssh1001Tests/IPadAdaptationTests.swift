import CoreGraphics
import Foundation
import UIKit
import XCTest
@testable import Ssh1001

final class IPadAdaptationTests: XCTestCase {

    @MainActor
    func testIPadKeyboardOverlapAndHardwareKeyCommands() {
        // 1. Floating / undocked iPad keyboard (small width compared to window bounds) reports 0 overlap
        let screenBounds = CGRect(x: 0, y: 0, width: 1024, height: 768)
        let floatingEndFrame = CGRect(x: 320, y: 420, width: 320, height: 240)
        XCTAssertEqual(AgKeyboard.dockedOverlapHeight(localKeyboardFrame: floatingEndFrame, containerBounds: screenBounds), 0)

        let dockedEndFrame = CGRect(x: 0, y: 468, width: 1024, height: 300)
        XCTAssertEqual(AgKeyboard.dockedOverlapHeight(localKeyboardFrame: dockedEndFrame, containerBounds: screenBounds), 300)

        // 2. TerminalKeyResponderView matches active theme keyboardAppearance, Option/Alt, F1-F12, and iPad Cmd HUD commands
        let responder = TerminalKeyResponderView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let expectedAppearance: UIKeyboardAppearance = AgPalette.currentSkin.isLight ? .light : .dark
        XCTAssertEqual(responder.keyboardAppearance, expectedAppearance)

        var sentSequences: [String] = []
        var zoomedDeltas: [Int] = []
        var openedOps = false
        var openedSftp = false
        var closedTab = false
        var selectedTabs: [Int] = []

        responder.onSendRawSequence = { sentSequences.append($0) }
        responder.onZoomFontShortcut = { zoomedDeltas.append($0) }
        responder.onOpenOpsShortcut = { openedOps = true }
        responder.onOpenSftpShortcut = { openedSftp = true }
        responder.onCloseTabShortcut = { closedTab = true }
        responder.onSelectTabIndexShortcut = { selectedTabs.append($0) }

        let cmds = responder.keyCommands ?? []
        XCTAssertTrue(cmds.contains(where: { $0.input == UIKeyCommand.f1 }))
        XCTAssertTrue(cmds.contains(where: { $0.input == UIKeyCommand.f12 }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "b" && $0.modifierFlags == [.alternate] }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "o" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "运维" }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "e" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "文件" }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "w" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "关闭会话" }))

        if let f5 = cmds.first(where: { $0.input == UIKeyCommand.f5 }), let action = f5.action {
            _ = responder.perform(action, with: f5)
        }
        if let altB = cmds.first(where: { $0.input == "b" && $0.modifierFlags == [.alternate] }), let action = altB.action {
            _ = responder.perform(action, with: altB)
        }
        if let cmdPlus = cmds.first(where: { $0.input == "=" && $0.modifierFlags == [.command] }), let action = cmdPlus.action {
            _ = responder.perform(action, with: cmdPlus)
        }
        if let cmdOps = cmds.first(where: { $0.input == "o" && $0.modifierFlags == [.command] }), let action = cmdOps.action {
            _ = responder.perform(action, with: cmdOps)
        }
        if let cmdSftp = cmds.first(where: { $0.input == "e" && $0.modifierFlags == [.command] }), let action = cmdSftp.action {
            _ = responder.perform(action, with: cmdSftp)
        }
        if let cmdClose = cmds.first(where: { $0.input == "w" && $0.modifierFlags == [.command] }), let action = cmdClose.action {
            _ = responder.perform(action, with: cmdClose)
        }
        if let cmdTab3 = cmds.first(where: { $0.input == "3" && $0.modifierFlags == [.command] }), let action = cmdTab3.action {
            _ = responder.perform(action, with: cmdTab3)
        }

        XCTAssertEqual(sentSequences, ["\u{1B}[15~", "\u{1B}b"])
        XCTAssertEqual(zoomedDeltas, [1])
        XCTAssertTrue(openedOps)
        XCTAssertTrue(openedSftp)
        XCTAssertTrue(closedTab)
        XCTAssertEqual(selectedTabs, [2])
    }
}
