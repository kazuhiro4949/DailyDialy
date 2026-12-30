//
//  AdaptiveLayoutUITests.swift
//  DailyDiaryUITests
//

import XCTest

/// 開閉や回転をまたいで編集を続けられるかを確認する。日記は一時フォルダのダミーだけを使う。
class DiaryUITestCase: XCTestCase {
    static let longDiary = (1...80).map { "\($0)行目 検証用の日記テキストです。" }.joined(separator: "\n")

    var app: XCUIApplication!
    var editor: XCUIElement { app.textViews.firstMatch }
    var editorText: String { editor.value as? String ?? "" }

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    func launch(_ diary: String = DiaryUITestCase.longDiary, orientation: UIDeviceOrientation = .portrait, extra: Int = 0, pastDays: String = "") {
        XCUIDevice.shared.orientation = orientation
        app = XCUIApplication()
        app.launchEnvironment["UITEST_DIARY_SEED"] = diary
        app.launchEnvironment["UITEST_DIARY_PAST_DAYS"] = pastDays
        app.launchEnvironment["UITEST_EXTRA_KEYBOARD_HEIGHT"] = "\(extra)"
        // 前回のテストで選んだ日付を引き継がない
        app.launchArguments += ["-SelectedDate", "none"]
        // 標準のサイドバーボタンなど、システムの文言も日本語で探す
        app.launchArguments += ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
    }

    @MainActor
    func fold(_ angle: CGFloat) {
        XCUIDevice.shared.hinge?.angle = angle
        sleep(2)
    }

    @MainActor
    func beginEditing(x: CGFloat = 0.3, y: CGFloat = 0.3) {
        for _ in 0..<3 {
            editor.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 3) { return }
        }
        XCTFail("キーボードが表示されない")
    }

    /// 本文の余白からキーボードの上へ、指を離さずゆっくり下ろす。
    @MainActor
    func dragKeyboardDown() {
        let start = editor.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.97))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    /// 短文でも、下へのドラッグでキーボードを閉じ、続きから編集できること。
    @MainActor
    func checkDragDismissAndEditAgain(_ name: String) {
        beginEditing()
        app.typeText("A")
        let text = editorText
        dragKeyboardDown()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), name)
        capture("dismiss-\(name)")
        XCTAssertFalse(app.buttons["箇条書き"].exists, "編集していないときはボタンを出さない \(name)")
        XCTAssertEqual(editorText, text, name)

        beginEditing()
        app.typeText("B")
        XCTAssertEqual(editorText.count, text.count + 1, name)
        XCTAssertTrue(editorText.contains("B"), name)
        capture("edit-again-\(name)")
    }

    static let toolbarLabels = ["箇条書き", "数値リスト", "ヘルスケア", "時刻"]

    /// キーボード上の4ボタンが1組だけ表示され、すべて使えること。
    @MainActor
    func checkKeyboardToolbar(_ name: String) {
        beginEditing()
        sleep(1)
        capture("toolbar-\(name)")
        for label in Self.toolbarLabels {
            let buttons = app.buttons.matching(identifier: label)
            XCTAssertEqual(buttons.count, 1, "\(name) \(label)")
            XCTAssertTrue(buttons.firstMatch.isHittable, "\(name) \(label)")
            print("TOOLBAR \(name) \(label) \(buttons.firstMatch.frame) keyboard=\(app.keyboards.firstMatch.frame)")
        }

        let before = editorText
        app.buttons["箇条書き"].tap()
        app.buttons["数値リスト"].tap()
        app.buttons["時刻"].tap()
        let inserted = editorText
        XCTAssertGreaterThan(inserted.count, before.count + 10, name)
        XCTAssertTrue(inserted.contains("- ") && inserted.contains("1. "), name)
        XCTAssertNotNil(inserted.range(of: "[0-9]{2}:[0-9]{2}:[0-9]{2}", options: .regularExpression), name)

        app.buttons["ヘルスケア"].tap()
        XCTAssertTrue(app.buttons["当日"].waitForExistence(timeout: 5), name)
        sleep(1)
        capture("health-\(name)")
        // 選択画面の外側をタップして閉じる
        app.descendants(matching: .any).matching(identifier: "PopoverDismissRegion").firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["当日"].waitForNonExistence(timeout: 5), name)
        XCTAssertEqual(editorText, inserted, name)
    }

    @MainActor
    func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 横長の広い画面だけに出る、標準のサイドバーボタン。
    /// 文言はアプリの対応言語で変わるため、英語と日本語の両方で探す。
    var sidebarToggle: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Show Sidebar", "サイドバーを表示"])).firstMatch
    }

    /// サイドバーを使う画面では標準のボタン、シートを使う画面ではカレンダーボタンから開く。
    @MainActor
    func openCalendar() {
        let button = app.buttons["カレンダー"].firstMatch
        if button.exists {
            button.tap()
        } else {
            XCTAssertTrue(sidebarToggle.waitForExistence(timeout: 5), "カレンダーを開くボタンがない")
            sidebarToggle.tap()
        }
        XCTAssertTrue(app.staticTexts["カレンダー"].waitForExistence(timeout: 5))
        sleep(1)
    }

    /// カレンダーに表示中の月の見出し。日付のセルは「日」を含むので除く。
    @MainActor
    func calendarMonth(_ date: Date) -> XCUIElement {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy年M月"
        let predicate = NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS '日'", formatter.string(from: date))
        return app.collectionViews.firstMatch.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// カレンダーが日記の左に並び、日記を隠していないこと。幅はシステムが決めるので固定しない。
    @MainActor
    func assertCalendarBesideEditor(_ name: String) {
        XCTAssertTrue(app.staticTexts["カレンダー"].exists, name)
        XCTAssertFalse(app.otherElements["PopoverDismissRegion"].exists, "シートではない \(name)")
        XCTAssertTrue(editor.isHittable, name)
        XCTAssertGreaterThanOrEqual(editor.frame.minX, app.collectionViews.firstMatch.frame.maxX - 1, name)
    }

    /// カレンダーが日記の上にシートで出ていること。
    @MainActor
    func assertCalendarSheet(_ name: String) {
        XCTAssertTrue(app.staticTexts["カレンダー"].waitForExistence(timeout: 5), name)
        XCTAssertFalse(editor.exists && editor.isHittable, name)
        XCTAssertFalse(sidebarToggle.exists && sidebarToggle.isHittable, name)
    }

    /// 自動の「…」はキーボード表示中に反応しないため、出ないこと。
    @MainActor
    func assertNoOverflow(_ name: String) {
        XCTAssertFalse(app.buttons["BottomOverflowBarButtonItem"].exists, name)
    }

    @MainActor
    func chooseFromMenu(_ title: String, _ name: String) {
        app.buttons["日記の操作"].tap()
        let item = app.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "メニューが開かない \(name) \(title)")
        if title == "カレンダー" { capture("menu-\(name)") }
        item.tap()
        sleep(1)
    }
}

final class FoldEditingUITests: DiaryUITestCase {
    override func setUpWithError() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "折りたたみ端末のみ")
        XCUIDevice.shared.hinge?.angle = 0
    }

    @MainActor
    func testTypingContinuesAtCaret() {
        launch()
        beginEditing()
        app.typeText("AAA")
        for (index, angle) in [CGFloat.pi, CGFloat.pi / 2, 0].enumerated() {
            fold(angle)
            XCTAssertTrue(app.keyboards.firstMatch.exists)
            app.typeText("\(index)")
            capture("typing-\(index)")
        }
        XCTAssertTrue(editorText.contains("AAA012"))
    }

    /// 選択範囲は外から読めないので、折りたたんだ後の入力が選択部分だけを置き換えるかで確かめる。
    @MainActor
    func testSelectionIsKept() {
        launch("SELECTED\n二行目")
        beginEditing(x: 0.8, y: 0.8)
        sleep(1)
        // 1行目の単語の上
        editor.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 50, dy: 130)).doubleTap()
        // 選択できると編集メニューが出る
        XCTAssertTrue(app.menuItems.firstMatch.waitForExistence(timeout: 5) || app.buttons["コピー"].exists)
        capture("selection-before")
        fold(CGFloat.pi)
        capture("selection-open")
        fold(0)
        capture("selection-closed")
        app.typeText("X")
        XCTAssertEqual(editorText, "X\n二行目")
    }

    @MainActor
    func testCompositionIsKept() throws {
        launch("本文")
        beginEditing()
        let key = app.keys["か"]
        try XCTSkipUnless(key.exists, "日本語かなキーボードのみ")
        key.tap()
        fold(CGFloat.pi)
        capture("composition-open")
        app.keys["さ"].tap()
        fold(0)
        capture("composition-closed")
        XCTAssertTrue(editorText.contains("かさ"), editorText)
    }

    @MainActor
    func testDragDismissesKeyboardClosedAndOpen() {
        launch("短い日記")
        checkDragDismissAndEditAgain("closed")
        fold(CGFloat.pi)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        checkDragDismissAndEditAgain("open")
        fold(0)
        checkDragDismissAndEditAgain("reclosed")
    }

    @MainActor
    func testKeyboardToolbarClosedAndOpen() {
        launch("短い日記")
        XCTAssertFalse(app.buttons["箇条書き"].exists)
        checkKeyboardToolbar("closed")
        fold(CGFloat.pi)
        checkKeyboardToolbar("open")
        fold(0)
        checkKeyboardToolbar("reclosed")
    }

    /// 実機の分割キーボードと同じ狭さで、キーボードを出したまま日付とカレンダーを操作できること。
    @MainActor
    func testMenuWhileTypingBesideCalendar() {
        launch("短い日記", extra: 80)
        fold(CGFloat.pi)
        openCalendar()
        capture("bar-open-nokeyboard")
        for title in ["設定", "前日", "翌日"] {
            XCTAssertTrue(app.buttons[title].isHittable, title)
        }
        XCTAssertFalse(app.buttons["カレンダーを閉じる"].exists, "標準のサイドバーボタンと重複しない")
        assertNoOverflow("キーボードなし")

        beginEditing(y: 0.25)
        app.typeText("A")
        capture("bar-open-keyboard")
        assertNoOverflow("キーボードあり")

        chooseFromMenu("前日", "open")
        XCTAssertEqual(editorText, "")
        chooseFromMenu("翌日", "open")
        XCTAssertTrue(editorText.contains("A"))

        beginEditing(y: 0.25)
        app.typeText("B")
        let text = editorText
        chooseFromMenu("カレンダーを閉じる", "open")
        XCTAssertFalse(app.staticTexts["カレンダー"].exists)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        app.typeText("C")
        XCTAssertEqual(editorText.count, text.count + 1)
        XCTAssertTrue(editorText.contains("BC"), "閉じても続きから入力できる")
        chooseFromMenu("カレンダー", "open")
        XCTAssertTrue(app.staticTexts["カレンダー"].exists)
        app.typeText("D")
        XCTAssertTrue(editorText.contains("BCD"), "開いても続きから入力できる")

        chooseFromMenu("設定", "open")
        XCTAssertTrue(app.staticTexts["エディタ設定"].waitForExistence(timeout: 5))
        capture("settings-open")
    }

    /// 標準のサイドバーボタンと「完了」での開閉。選択範囲は開閉後も残ること。
    @MainActor
    func testSidebarTogglesAndKeepsSelection() {
        launch("SELECTED")
        fold(CGFloat.pi)
        for _ in 0..<2 {
            openCalendar()
            assertCalendarBesideEditor("sidebar")
            app.buttons["完了"].firstMatch.tap()
            sleep(1)
            XCTAssertFalse(app.staticTexts["カレンダー"].exists)
            XCTAssertLessThan(editor.frame.minX, 200)
        }

        beginEditing()
        sleep(1)
        editor.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 50, dy: 145 - editor.frame.minY)).doubleTap()
        sleep(1)
        capture("select-before")
        chooseFromMenu("カレンダー", "select")
        capture("select-opened")
        chooseFromMenu("カレンダーを閉じる", "select")
        capture("select-closed")
        app.typeText("X")
        XCTAssertEqual(editorText, "X", "選択したままなので置き換わる")
    }

    @MainActor
    func testMenuWhileTypingClosed() {
        launch("短い日記")
        capture("bar-closed-nokeyboard")
        assertNoOverflow("閉・キーボードなし")
        beginEditing()
        app.typeText("A")
        capture("bar-closed-keyboard")
        assertNoOverflow("閉・キーボードあり")
        chooseFromMenu("前日", "closed")
        XCTAssertEqual(editorText, "")
        chooseFromMenu("翌日", "closed")
        XCTAssertTrue(editorText.contains("A"))
        chooseFromMenu("カレンダー", "closed")
        XCTAssertTrue(app.staticTexts["カレンダー"].waitForExistence(timeout: 5))
        app.buttons["完了"].firstMatch.tap()
        sleep(1)
        beginEditing()
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        capture("bar-closed-landscape-keyboard")
        assertNoOverflow("閉・横・キーボードあり")
        XCTAssertTrue(app.buttons["日記の操作"].isHittable)
    }

    @MainActor
    func testCaretStaysVisibleFromOpenRotated() {
        launch()
        fold(CGFloat.pi)
        for _ in 0..<6 { editor.swipeUp(velocity: .fast) }
        beginEditing(x: 0.3, y: 0.7)
        app.typeText("CARET")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        capture("caret-open-rotated")
        fold(0)
        sleep(3)
        capture("caret-closed-rotated")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        app.typeText("END")
        XCTAssertTrue(editorText.contains("CARETEND"))
    }
}

final class FoldBottomSpaceUITests: DiaryUITestCase {
    override func setUpWithError() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "折りたたみ端末のみ")
        XCUIDevice.shared.hinge?.angle = 0
    }

    /// 末尾の行を上へ送った状態で開閉しても、末尾から入力を続けられること。
    @MainActor
    func testTypingAtScrolledEndAcrossFolding() {
        launch()
        for _ in 0..<8 { editor.swipeUp(velocity: .fast) }
        capture("fold-end-scrolled")
        beginEditing(y: 0.5)
        app.typeText("END")
        var expected = Self.longDiary + "END"
        for (index, angle) in [CGFloat.pi, 0].enumerated() {
            fold(angle)
            capture("fold-end-\(index)")
            app.typeText("\n\(index)")
            expected += "\n\(index)"
            capture("fold-end-typed-\(index)")
            XCTAssertEqual(editorText, expected)
        }
        dragKeyboardDown()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture("fold-end-dismissed")
    }
}

final class FoldCalendarUITests: DiaryUITestCase {
    override func setUpWithError() throws {
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "折りたたみ端末のみ")
        XCUIDevice.shared.hinge?.angle = 0
    }

    @MainActor
    func testSheetBecomesSidebarAndBack() {
        launch()
        openCalendar()
        capture("calendar-closed")
        fold(CGFloat.pi)
        capture("calendar-open")
        assertCalendarBesideEditor("open")

        beginEditing()
        app.typeText("SIDEBAR")
        capture("calendar-open-typing")
        fold(CGFloat.pi / 2)
        capture("calendar-half")
        assertCalendarBesideEditor("half")
        fold(0)
        capture("calendar-reclosed")
        XCTAssertFalse(app.staticTexts["カレンダー"].exists, "入力中はシートで本文を覆わない")
        // サイドバーを出したまま閉じると、キーボードも閉じることがある
        beginEditing()
        app.typeText("KEPT")
        XCTAssertTrue(editorText.contains("SIDEBAR") && editorText.contains("KEPT"))

        fold(CGFloat.pi)
        assertCalendarBesideEditor("reopened")
        chooseFromMenu("前日", "reopened")
        XCTAssertEqual(editorText, "", "前日には日記がない")
        capture("calendar-previous-day")
        app.buttons["今日"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(editorText.contains("SIDEBAR") && editorText.contains("KEPT"))
        XCTAssertTrue(app.staticTexts["カレンダー"].exists)
    }

    /// 開いたまま縦長にするとシート、横長に戻すとサイドバーになり、開閉の状態を引き継ぐこと。
    @MainActor
    func testRotationSwitchesSidebarAndSheet() {
        launch()
        fold(CGFloat.pi)
        openCalendar()
        assertCalendarBesideEditor("wide")
        XCTAssertTrue(calendarMonth(Date()).exists, "サイドバーが開く間に表示月がずれない")
        for round in 0..<2 {
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(3)
            capture("rotation-tall-\(round)")
            assertCalendarSheet("tall-\(round)")
            XCUIDevice.shared.orientation = .portrait
            sleep(3)
            capture("rotation-wide-\(round)")
            assertCalendarBesideEditor("wide-\(round)")
            XCTAssertTrue(calendarMonth(Date()).exists, "表示月がずれない wide-\(round)")
        }

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        app.buttons["完了"].firstMatch.tap()
        sleep(1)
        XCTAssertFalse(app.staticTexts["カレンダー"].exists, "シートの後ろにサイドバーが残らない")
        XCTAssertTrue(editor.isHittable)
        capture("rotation-tall-closed")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        XCTAssertFalse(app.staticTexts["カレンダー"].exists, "閉じたことも引き継ぐ")
        XCTAssertTrue(sidebarToggle.waitForExistence(timeout: 5))
    }

    @MainActor
    func testClosedLandscapeCalendar() {
        launch(orientation: .landscapeLeft)
        openCalendar()
        capture("calendar-closed-landscape")
        assertCalendarSheet("closed-landscape")
    }
}

final class CommonDeviceUITests: DiaryUITestCase {
    /// 末尾の行を上までスクロールし、そのまま入力でき、余計な文字が増えないこと。
    @MainActor
    func testLastLineScrollsUpAndAcceptsInput() {
        launch()
        for _ in 0..<8 { editor.swipeUp(velocity: .fast) }
        sleep(1)
        capture("end-scrolled")
        // 余白をタップすると末尾にカーソルが入る
        beginEditing(y: 0.5)
        app.typeText("END")
        capture("end-typing")
        XCTAssertEqual(editorText, Self.longDiary + "END")
        editor.swipeUp(velocity: .slow)
        app.typeText("\nNEXT")
        capture("end-newline")
        XCTAssertEqual(editorText, Self.longDiary + "END\nNEXT")
        dragKeyboardDown()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture("end-dismissed")
    }

    @MainActor
    func testDragDismissesKeyboardWithShortText() {
        launch("短い日記")
        checkDragDismissAndEditAgain("short")
    }

    @MainActor
    func testKeyboardToolbar() {
        launch("短い日記")
        XCTAssertFalse(app.buttons["箇条書き"].exists)
        checkKeyboardToolbar("single")
    }

    @MainActor
    func testListButtonsAfterEmoji() {
        launch("😀")
        beginEditing()
        app.buttons["箇条書き"].tap()
        app.buttons["数値リスト"].tap()
        app.buttons["時刻"].tap()
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(editorText.contains("- "))
    }

    @MainActor
    func testCalendarAndRotation() {
        launch()
        capture("portrait-editor")
        openCalendar()
        capture("portrait-calendar")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        capture("landscape-calendar")
        app.buttons["完了"].firstMatch.tap()
        sleep(1)
        capture("landscape-editor")
        beginEditing()
        app.typeText("ROTATE")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        app.typeText("OK")
        XCTAssertTrue(editorText.contains("ROTATEOK"))
        capture("portrait-typing")
    }
}
