import XCTest
@testable import UsageMenuBar

@MainActor
final class SourcesModelTests: XCTestCase {
    func testLocalQuotaMissDoesNotAskForSignIn() {
        XCTAssertEqual(SourceRecovery("needs_configuration", "local_cache", cli: true), .checkAgain)
        XCTAssertEqual(SourceRecovery("needs_configuration", nil, cli: true), .setUp)
        XCTAssertEqual(SourceRecovery("auth_error", "cli", cli: true), .signIn)
        XCTAssertEqual(SourceRecovery("auth_error", nil, cli: false), .setUp)
        XCTAssertEqual(SourceRecovery("error", "cli", cli: true), .checkAgain)
    }

    func testASourceTheSettingsFileNamesHasALineOnlyIfItsToolIsHere() throws {
        let source = SourceSetup(id: "kimi", name: "Kimi Code", method: "", help: "",
                                 fields: [SourceField(key: "KIMI_CODE_API_KEY", label: "", kind: "secret")])
        func status(_ more: String) throws -> SourceStatus {
            try JSONDecoder().decode(SourceStatus.self, from: Data(#"{"id":"kimi","mode":"off","fields":[],"version":null\#(more)}"#.utf8))
        }
        func visible(_ status: SourceStatus, _ choice: ConnectionChoice? = nil) -> Bool {
            SourcesPage.isInUse(source, choice: choice, status: status, logs: [], hasReading: false)
        }
        XCTAssertTrue(visible(try status(#","pinnedOff":true,"found":true"#)))
        XCTAssertFalse(visible(try status(#","pinnedOff":true,"found":false"#)))
        // An older collector does not say it.
        let plain = try status("")
        XCTAssertNil(plain.pinnedOff)
        XCTAssertFalse(visible(plain))
    }

    func testTheNoteForAPinnedSourceSaysWhatToTakeOffTheList() {
        func note(_ id: String, _ name: String, pinned: [String], found: Bool = true) -> String? {
            pinnedOffNote(SourceSetup(id: id, name: name, method: "", help: "", fields: []), Dictionary(uniqueKeysWithValues: pinned.map {
                ($0, SourceStatus(id: $0, mode: "off", fields: [], version: nil, pinnedOff: true, found: found))
            }))
        }
        XCTAssertEqual(note("kimi", "Kimi Code", pinned: ["kimi"]), "USAGE_HUB_DISABLE_PROVIDERS in ~/.usage-hub/env keeps Kimi Code off, "
            + "whatever is chosen here.\nTake “kimi” off that list, and it is read again within about a minute.")
        XCTAssertNil(note("kimi", "Kimi Code", pinned: ["claude"]))
        // Muse can have a line for its app alone. Nothing would be read then.
        XCTAssertEqual(note("muse", "Muse", pinned: ["muse"], found: false)?.contains("Take"), false)
        // Naming Claude stops Fable too, and only Claude is on that list.
        XCTAssertEqual(note("claude-fable", "Claude Fable", pinned: ["claude", "claude-fable"])?.contains("that list"), false)
        XCTAssertEqual(note("claude-fable", "Claude Fable", pinned: ["claude-fable"])?.contains("“claude-fable”"), true)
    }

    func testLoginHelpPreservesTheSelectedAccountFolder() {
        for (id, key) in [("codex", "CODEX_HOME"), ("grok", "GROK_HOME"), ("claude", "CLAUDE_CONFIG_DIR")] {
            let folder = "/tmp/Profile B"
            let status = SourceStatus(id: id, mode: "on", fields: [
                .init(key: key, set: true, from: "app", value: folder)
            ], version: nil)
            XCTAssertTrue(signInCommand(id, status)?.command.hasPrefix("\(key)=\"/tmp/Profile B\" \(id)") == true)
        }
    }

    func testChangingWidgetLanguageAtLaunchPreservesPrivateProfiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("desktop-connections.json")
        let input = Data(#"{"version":1,"language":"other","extension":true,"sources":{"claude":{"mode":"on","customSourceField":"keep","accounts":[{"key":"a1","privateField":17,"values":{"CLAUDE_CONFIG_DIR":"Test B"}}]}}}"#.utf8)
        try input.write(to: file)
        let prefs = DesktopPreferences(file: file, catalog: [], onSave: {})
        prefs.shareLanguageWithWidget()
        var expected = try XCTUnwrap(JSONSerialization.jsonObject(with: input) as? [String: Any])
        expected["language"] = AppLanguage.chosen?.rawValue
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
        XCTAssertEqual(saved, expected as NSDictionary)
        XCTAssertEqual(prefs.choices.sources["claude"]?.accounts.first?.key, "a1")
    }

    func testTheDemoShowsTheVersionOfTheAppItRunsIn() async {
        let model = SourcesModel()
        await model.check(demo: true)
        XCTAssertFalse(model.statuses.isEmpty)
        XCTAssertEqual(
            model.collectorVersion,
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
    }

    // An older collector left running by `npx burnrings` is used as it is.
    func testACollectorOfAnotherVersionIsSaidToComeFromOutsideTheApp() {
        XCTAssertEqual(collectorVersionLine("0.10.2", app: "0.10.2"), tr("Version %@", "0.10.2"))
        // A `swift run` build has no version to compare with.
        XCTAssertEqual(collectorVersionLine("0.10.2", app: nil), tr("Version %@", "0.10.2"))
        let other = collectorVersionLine("0.10.1", app: "0.10.2")
        XCTAssertTrue(other.contains("0.10.1") && other.contains("0.10.2"), other)
        XCTAssertNotEqual(other, tr("Version %@", "0.10.1"))
    }

    func testABalanceIsNamedInTheAppsLanguage() {
        let prepaid = UsageBalance(label: "Available balance (CNY)", value: 8, unit: "CNY", approximate: nil)
        XCTAssertEqual(namedBalance(prepaid), tr("balance %@", "¥8.00"))
        let credits = UsageBalance(label: "Available credits", value: 12, unit: "credits", approximate: nil)
        XCTAssertEqual(namedBalance(credits), tr("%@ credits", "12"))
    }
}
