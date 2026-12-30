//
//  DiaryListUITests.swift
//  DailyDiaryUITests
//

import XCTest

/// カレンダー画面の「リスト」から、日記を探して開けるかを確認する。
final class DiaryListUITests: DiaryUITestCase {
    private var entries: XCUIElementQuery { app.buttons.matching(identifier: "diary-entry") }
    private var listTab: XCUIElement { app.segmentedControls.buttons["リスト"] }

    private func entry(containing text: String) -> XCUIElement {
        entries.matching(NSPredicate(format: "value CONTAINS %@", text)).firstMatch
    }

    override func tearDown() {
        XCUIDevice.shared.hinge?.angle = 0
        super.tearDown()
    }

    /// シートではリストから開くと日記に戻り、次に開いたときもリストのまま。
    @MainActor
    func testOpenEntryFromSheet() {
        XCUIDevice.shared.hinge?.angle = 0
        launch("今日の日記", pastDays: "1,3,40")
        openCalendar()
        capture("list-closed-calendar")
        listTab.tap()
        XCTAssertTrue(entry(containing: "今日の日記").waitForExistence(timeout: 5))
        XCTAssertTrue(entry(containing: "今日の日記").isSelected)
        XCTAssertEqual(entries.count, 4)
        XCTAssertFalse(app.buttons["編集"].exists)
        capture("list-closed")

        entry(containing: "3日前の日記です。").tap()
        XCTAssertTrue(listTab.waitForNonExistence(timeout: 5), "シートが閉じる")
        XCTAssertTrue(editorText.hasPrefix("3日前の日記です。"))

        app.buttons["カレンダー"].firstMatch.tap()
        XCTAssertTrue(entry(containing: "3日前の日記です。").waitForExistence(timeout: 5), "リストのまま開く")
        XCTAssertTrue(entry(containing: "3日前の日記です。").isSelected)
        app.segmentedControls.buttons["カレンダー"].tap()
        XCTAssertTrue(app.staticTexts["カレンダー"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["編集"].exists)
    }

    /// サイドバーでは並べたまま日記が切り替わり、入力がすぐプレビューに出る。
    @MainActor
    func testListBesideEditor() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "折りたたみ端末のみ")
        fold(.pi)
        launch("今日の日記", pastDays: "1,3,40")
        openCalendar()
        listTab.tap()
        let past = entry(containing: "1日前の日記です。")
        XCTAssertTrue(past.waitForExistence(timeout: 5))
        capture("list-open")
        past.tap()
        XCTAssertTrue(past.waitForExistence(timeout: 5), "リストは閉じない")
        XCTAssertTrue(past.isSelected)
        XCTAssertTrue(editorText.hasPrefix("1日前の日記です。"))

        entry(containing: "今日の日記").tap()
        sleep(1)
        XCTAssertEqual(editorText, "今日の日記")
        beginEditing()
        app.typeText("ABC")
        XCTAssertTrue(entry(containing: "ABC").waitForExistence(timeout: 5), "入力中の本文が出る")
        XCTAssertEqual(entries.count, 4)
        capture("list-open-typing")

        entry(containing: "1日前の日記です。").tap()
        sleep(1)
        XCTAssertTrue(entry(containing: "ABC").exists, "離れた後も編集後の本文が残る")
        XCTAssertFalse(entry(containing: "ABC").isSelected)
    }
}
