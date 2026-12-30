import Foundation
import XCTest
@testable import Ssh1001

final class AppVersionTests: XCTestCase {

    @MainActor
    func testVersionAndBuildNumberConsistency() {
        let app = AppCoordinator()
        XCTAssertEqual(SettingsStore.fallbackVersion, "2.10.0")
        XCTAssertEqual(SettingsStore.buildNumber, 21000)
        XCTAssertEqual(app.settings.appVersion, "2.10.0")
        let bundleBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        if let bundleBuild, !bundleBuild.isEmpty {
            XCTAssertEqual(bundleBuild, "21000")
        }
    }

    @MainActor
    func testAppCoordinatorVersionConsistency() {
        let app = AppCoordinator()
        XCTAssertEqual(SettingsStore.fallbackVersion, "2.10.0")
        XCTAssertEqual(SettingsStore.buildNumber, 21000)
        XCTAssertEqual(app.settings.appVersion, "2.10.0")
    }

    func testAppBundleIncludesCompiledAppIconMetadata() throws {
        let hostBundle = Bundle(for: AppCoordinator.self)
        guard hostBundle.bundlePath.hasSuffix(".app") else { return }
        let plistURL = hostBundle.bundleURL.appendingPathComponent("Info.plist")
        let plistData = try Data(contentsOf: plistURL)
        let rawPlist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        let info = rawPlist ?? hostBundle.infoDictionary ?? [:]
        for key in ["CFBundleIcons", "CFBundleIcons~ipad"] {
            let icons = info[key] as? [String: Any]
            let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
            XCTAssertEqual(primary?["CFBundleIconName"] as? String, "AppIcon", "Missing \(key) AppIcon in \(plistURL.path)")
        }
        XCTAssertNotNil(hostBundle.path(forResource: "Assets", ofType: "car"))
    }
}
