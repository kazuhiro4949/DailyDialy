//
//  DailyDiaryTests.swift
//  DailyDiaryTests
//
//  Created by kazuhiro on 2026/01/24.
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import DailyDiary

/// 既存の日記を読めなくしないための、保存形式のテスト。一時フォルダだけを使う。
@MainActor
struct DiaryStorageTests {
    private let space: URL
    private let date: Date

    init() throws {
        space = FileManager.default.temporaryDirectory.appendingPathComponent("StorageTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: space, withIntermediateDirectories: true)
        date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 5)))
    }

    private func write(_ text: String, to path: String) throws {
        let url = space.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    @Test func spaceFolderNameIsUnchanged() {
        #expect(SpaceManager.diarySpaceFolderName == "DiarySpace.diaryspace")
    }

    @Test func createsFileInExistingFormat() throws {
        let url = try #require(DiaryFileManager.createNextDiaryFile(for: date, in: space))
        #expect(url.path == space.appendingPathComponent("2026/03/2026-03-05.txt").path)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func existingFileIsReusedWithoutChange() throws {
        try write("既存の日記 😀\n二行目", to: "2026/03/2026-03-05.txt")
        let url = try #require(DiaryFileManager.createNextDiaryFile(for: date, in: space))
        #expect(try String(contentsOf: url, encoding: .utf8) == "既存の日記 😀\n二行目")
    }

    @Test func otherFileNamesAreIgnored() throws {
        try write("メモ", to: "2026/03/2026-03-05-01.txt")
        try write("メモ", to: "2026/03/2026-03-05.md")
        #expect(DiaryFileManager.listDiaryFiles(for: date, in: space).isEmpty)
    }

    @Test func editingExistingDiaryKeepsPlainUTF8() throws {
        try write("前の本文", to: "2026/03/2026-03-05.txt")
        let state = DiaryState()
        state.selectedDate = date
        state.refreshFiles(in: space, createIfMissing: false)
        state.loadSelectedFile()
        #expect(state.editorText == "前の本文")

        state.editorText = "前の本文\n- 追記 👨‍👩‍👧"
        state.handleEditorTextChange(in: space)
        let data = try Data(contentsOf: space.appendingPathComponent("2026/03/2026-03-05.txt"))
        #expect(data == Data("前の本文\n- 追記 👨‍👩‍👧".utf8))
    }

    @Test func deletedOpenDiaryIsNotWrittenBack() throws {
        try write("消す本文", to: "2026/03/2026-03-05.txt")
        let state = DiaryState()
        state.selectedDate = date
        state.refreshFiles(in: space, createIfMissing: false)
        state.loadSelectedFile()
        try FileManager.default.removeItem(at: space.appendingPathComponent("2026/03/2026-03-05.txt"))
        state.refreshFiles(in: space, createIfMissing: false)
        state.persistCurrentEntryIfNeeded(in: space)
        #expect(DiaryFileManager.listDiaryFiles(for: date, in: space).isEmpty)
    }
}

/// 日記リストに出す日と、プレビューのテスト。一時フォルダだけを使う。
@MainActor
struct DiaryListTests {
    private let space: URL

    init() throws {
        space = FileManager.default.temporaryDirectory.appendingPathComponent("ListTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: space, withIntermediateDirectories: true)
    }

    private func write(_ text: String, to path: String) throws {
        let url = space.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    @Test func listsWrittenDaysNewestFirst() throws {
        try write("a", to: "2025/12/2025-12-31.txt")
        try write("b", to: "2026/03/2026-03-05.txt")
        try write("c", to: "2026/03/2026-03-20.txt")
        let entries = DiaryFileManager.listAllEntries(in: space)
        #expect(entries.map(\.url.lastPathComponent) == ["2026-03-20.txt", "2026-03-05.txt", "2025-12-31.txt"])
        #expect(DiaryMonth.group(entries).map(\.entries.count) == [2, 1])
        for entry in entries {
            #expect(DiaryFileManager.listDiaryFiles(for: entry.date, in: space).map(\.lastPathComponent) == [entry.url.lastPathComponent])
        }
    }

    @Test func skipsFilesThatCannotBeOpenedFromCalendar() throws {
        try write("", to: "2026/03/2026-03-01.txt")
        try write("x", to: "2026/02/2026-02-31.txt")
        try write("x", to: "2026/03/2026-04-01.txt")
        try write("x", to: "2026/03/2026-03-05-01.txt")
        try write("x", to: "2026/03/2026-03-05.md")
        try write("x", to: "2026-03-05.txt")
        #expect(DiaryFileManager.listAllEntries(in: space).isEmpty)
        #expect(DiaryFileManager.listAllEntries(in: space.appendingPathComponent("missing")).isEmpty)
    }

    @Test func previewSkipsBlankLines() throws {
        try write("\n  一行目 😀 \n\n二行目\n三行目\n四行目", to: "2026/03/2026-03-05.txt")
        let entry = try #require(DiaryFileManager.listAllEntries(in: space).first)
        #expect(DiaryFileManager.preview(of: entry.url) == "一行目 😀\n二行目\n三行目")
        #expect(DiaryFileManager.preview(of: space.appendingPathComponent("missing.txt")) == nil)
    }

    @Test func entryChangesWhenDiaryIsEdited() throws {
        try write("前", to: "2026/03/2026-03-05.txt")
        let before = try #require(DiaryFileManager.listAllEntries(in: space).first)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: before.url.path)
        let after = try #require(DiaryFileManager.listAllEntries(in: space).first)
        #expect(before != after)
        #expect(before.id == after.id)
    }
}

struct ListInsertionTests {
    @Test(arguments: ["😀", "👨‍👩‍👧", "本文😀😀"])
    func emojiBeforeCaret(text: String) {
        let end = (text as NSString).length
        #expect(!ListInsertion.isAtLineStart(in: text, location: end))
        #expect(ListInsertion.currentLinePrefix(in: text, upTo: end) == text)
        #expect(ListInsertion.numberedItem(in: text, location: end) == "\n1. ")
    }

    @Test func continuesNumberAfterEmoji() {
        let text = "😀😀😀\n3. りんご🍎"
        #expect(ListInsertion.numberedItem(in: text, location: (text as NSString).length) == "\n4. ")
        #expect(ListInsertion.numberedItem(in: text + "\n", location: (text as NSString).length + 1) == "4. ")
        #expect(ListInsertion.isAtLineStart(in: text, location: 7))
    }

    @Test func emptyText() {
        #expect(ListInsertion.isAtLineStart(in: "", location: 0))
        #expect(ListInsertion.numberedItem(in: "", location: 0) == "1. ")
    }
}

struct AdaptiveLayoutTests {
    @Test(arguments: [
        (CGSize(width: 951, height: 669), true),   // Duo 開いた状態
        (CGSize(width: 669, height: 951), false),  // Duo 開いて回転
        (CGSize(width: 466, height: 678), false),  // Duo 閉じた状態
        (CGSize(width: 678, height: 466), false),
        (CGSize(width: 956, height: 440), false),  // 大きいiPhoneの横向き
        (CGSize(width: 834, height: 1194), false), // iPad 縦
        (CGSize(width: 1194, height: 834), true),  // iPad 横
    ])
    func calendarPlacement(size: CGSize, besideEditor: Bool) {
        #expect(AdaptiveLayout.showsCalendarBesideEditor(in: size) == besideEditor)
    }

    @Test(arguments: [(0.0, false), (34, false), (98, false), (240, true), (376, true)])
    func keyboardDetection(bottomInset: CGFloat, isShown: Bool) {
        #expect(AdaptiveLayout.isKeyboardShown(bottomInset: bottomInset) == isShown)
    }

    @Test func editorInset() {
        func inset(_ width: CGFloat, system: CGFloat = 0, user: CGFloat = 0, pad: Bool = false) -> CGFloat {
            AdaptiveLayout.editorInset(containerWidth: width, systemInset: system, userInset: user, isPad: pad)
        }
        #expect(inset(382) == 16)
        #expect(inset(867) == 93.5)
        #expect(inset(382, user: 200) == 91)
        // iPadは従来どおり、システムの余白 + ユーザー設定
        #expect(inset(1194, system: 20, user: 80, pad: true) == 100)
        #expect(inset(834, system: 0, user: 0, pad: true) == 0)
    }
}

/// 大きさが変わったときの、選択・カーソル・表示位置のテスト。
@MainActor
struct EditorResizeTests {
    private let window: UIWindow
    private let container = ReadableTextContainerView()
    private let textView = DiaryTextView()
    private let line = "開閉しても読んでいた場所と入力位置を保つための、少し長めの検証用の文章です。"

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        textView.font = .systemFont(ofSize: 20)
        textView.textContainerInset = .zero
        textView.contentInsetAdjustmentBehavior = .never
        textView.inputView = UIView() // キーボードを出さずにフォーカスだけ当てる
        textView.text = (1...120).map { "\($0) \(line)" }.joined(separator: "\n")
        textView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(textView)
        container.textView = textView
        let leading = textView.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        let trailing = textView.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        container.horizontalConstraints = (leading, trailing)
        NSLayoutConstraint.activate([
            leading, trailing,
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        window.rootViewController?.view.addSubview(container)
    }

    private func resize(_ width: CGFloat, _ height: CGFloat) async throws {
        container.frame = CGRect(x: 0, y: 0, width: width, height: height)
        container.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let layoutManager = try #require(textView.textLayoutManager)
        layoutManager.ensureLayout(for: layoutManager.documentRange)
        textView.layoutIfNeeded()
    }

    @Test func caretAndSelectionSurviveFolding() async throws {
        try await resize(867, 372)
        textView.becomeFirstResponder()
        let selection = (textView.text as NSString).range(of: "90 開閉")
        textView.selectedRange = selection
        let caret = textView.caretRect(for: try #require(textView.selectedTextRange?.end))
        textView.setContentOffset(CGPoint(x: 0, y: caret.maxY - 360), animated: false)

        for (width, height) in [(382.0, 305.0), (594, 207), (669, 529), (867, 372)] {
            try await resize(width, height)
            #expect(textView.isFirstResponder)
            #expect(textView.selectedRange == selection)
            let caret = textView.caretRect(for: try #require(textView.selectedTextRange?.end))
            #expect(caret.minY >= textView.bounds.minY - 1 && caret.maxY <= textView.bounds.maxY + 1, "\(width)x\(height)")
        }
    }

    @Test func topStaysAtTop() async throws {
        textView.contentInset.top = 82
        try await resize(382, 662)
        textView.setContentOffset(CGPoint(x: 0, y: -82), animated: false)
        textView.contentInset.top = 66
        try await resize(867, 653)
        #expect(textView.contentOffset.y == -66)

        textView.becomeFirstResponder()
        textView.selectedRange = NSRange(location: 3, length: 0)
        textView.contentInset.top = 82
        try await resize(382, 305)
        // カーソルは行より1ptほど上にはみ出し、フォーカス中はその分だけずれる
        #expect(abs(textView.contentOffset.y + 82) < 2)
    }

    @Test func readingPositionSurvivesFolding() async throws {
        try await resize(867, 653)
        let target = (textView.text as NSString).range(of: "60 開閉").location
        let position = try #require(textView.position(from: textView.beginningOfDocument, offset: target))
        textView.setContentOffset(CGPoint(x: 0, y: textView.caretRect(for: position).minY), animated: false)
        try await resize(382, 662)
        #expect(abs(textView.caretRect(for: position).minY - textView.contentOffset.y) < 40)
    }

    // MARK: 本文の下の余白

    private var visible: CGRect { textView.bounds.inset(by: textView.adjustedContentInset) }

    private func caret() throws -> CGRect {
        textView.caretRect(for: try #require(textView.selectedTextRange?.end))
    }

    /// カーソルを末尾に置き、その行を表示領域の上端までスクロールする。
    private func scrollLastLineToTop() async throws {
        textView.becomeFirstResponder()
        textView.selectedRange = NSRange(location: (textView.text as NSString).length, length: 0)
        try await Task.sleep(for: .milliseconds(400))
        // スクロールできる範囲を超えないよう、半行ぶん手前で止める。
        let halfLine = try #require(textView.font).lineHeight / 2
        let y = try caret().minY - textView.adjustedContentInset.top - halfLine
        textView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
    }

    @Test func bottomSpaceFollowsVisibleHeight() async throws {
        let text = textView.text
        let lineHeight = try #require(textView.font).lineHeight
        func expectSpace(_ visibleHeight: CGFloat) {
            #expect(abs(textView.textContainerInset.bottom - (visibleHeight - lineHeight * 1.5)) < 1)
        }
        textView.contentInset.top = 82
        let sizes: [(CGFloat, CGFloat)] = [(382, 662), (382, 305), (867, 653), (867, 372)]
        for (width, height) in sizes {
            try await resize(width, height)
            expectSpace(height - 82)
            // 最下部までスクロールすると、末尾の行が表示領域の上端に来る。
            // contentSizeは末尾を表示するまで推定値なので、2回送る。
            for _ in 0..<2 {
                let y = textView.contentSize.height - textView.bounds.height
                textView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                try await Task.sleep(for: .milliseconds(50))
            }
            let end = textView.caretRect(for: textView.endOfDocument)
            // caretRectは行より1ptほど上にはみ出す
            #expect(end.minY >= visible.minY - 2 && end.minY < visible.minY + lineHeight, "\(width)x\(height)")
        }
        // 大きさは同じままバーの高さだけが変わる場合
        textView.contentInset.top = 66
        expectSpace(372 - 66)
        #expect(textView.contentInset.bottom == 0)
        #expect(textView.text == text)
    }

    /// 上端まで送った末尾の行が、入力や改行で動かないこと。
    @Test(arguments: ["あ", "\n", "\n\n\n"])
    func typingAtEndKeepsScrolledPosition(input: String) async throws {
        textView.contentInset.top = 82
        try await resize(382, 400)
        try await scrollLastLineToTop()
        let offset = textView.contentOffset.y
        for character in input {
            textView.insertText(String(character))
            try await Task.sleep(for: .milliseconds(400))
        }
        #expect(abs(textView.contentOffset.y - offset) < 3)
        #expect(try caret().minY >= visible.minY - 3 && caret().maxY <= visible.maxY)
    }

    /// 画面外のカーソルで入力したときは、余白ではなくカーソルの行が見えること。
    @Test(arguments: ["あ", "\n"])
    func typingRevealsOffscreenCaret(input: String) async throws {
        textView.contentInset.top = 82
        try await resize(382, 400)
        try await scrollLastLineToTop()
        textView.setContentOffset(CGPoint(x: 0, y: 500), animated: false)
        textView.insertText(input)
        try await Task.sleep(for: .milliseconds(500))
        #expect(try caret().minY >= visible.minY - 1 && caret().maxY <= visible.maxY + 3)
        // 下端に現れるだけで、上端まで飛ばない
        #expect(try caret().minY > visible.midY)
    }

    @Test func endAtTopSurvivesKeyboardAndFolding() async throws {
        textView.contentInset.top = 82
        try await resize(382, 662)
        try await scrollLastLineToTop()
        for (width, height) in [(382.0, 305.0), (867, 372), (867, 653), (382, 662)] {
            try await resize(width, height)
            #expect(try caret().minY >= visible.minY - 3 && caret().maxY <= visible.maxY + 1, "\(width)x\(height)")
        }
    }

    /// Duoの開閉と同じように画面から外して付け直しても、入力と選択を続けられること。
    @Test func focusReturnsAfterReattaching() async throws {
        try await resize(382, 400)
        textView.becomeFirstResponder()
        textView.selectedRange = NSRange(location: 5, length: 3)
        container.removeFromSuperview()
        #expect(!textView.isFirstResponder)
        try await Task.sleep(for: .milliseconds(50))
        window.rootViewController?.view.addSubview(container)
        try await Task.sleep(for: .milliseconds(100))
        #expect(textView.isFirstResponder)
        #expect(textView.selectedRange == NSRange(location: 5, length: 3))
    }

    /// 編集を終えていたときや、時間がたってから表示されたときは、キーボードを出さないこと。
    @Test(arguments: [true, false])
    func focusDoesNotReturnUnexpectedly(resignsFirst: Bool) async throws {
        try await resize(382, 400)
        textView.becomeFirstResponder()
        if resignsFirst {
            textView.resignFirstResponder()
            try await Task.sleep(for: .milliseconds(50))
        }
        container.removeFromSuperview()
        try await Task.sleep(for: .milliseconds(resignsFirst ? 50 : 1300))
        window.rootViewController?.view.addSubview(container)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!textView.isFirstResponder)
    }

    @Test func switchingToShortDiaryShowsText() async throws {
        textView.contentInset.top = 82
        try await resize(382, 662)
        textView.setContentOffset(CGPoint(x: 0, y: 2000), animated: false)
        textView.text = "短い日記"
        textView.contentOffset = CGPoint(x: 0, y: 2000)
        textView.scrollBackToText()
        #expect(textView.contentOffset.y == -82)
    }
}

/// SwiftUIに載せた状態での、最初の表示位置と日記の切り替えのテスト。
@MainActor
struct EditorTextViewTests {
    private static let long = (1...120).map { "\($0)行目 検証用の日記テキストです。" }.joined(separator: "\n")

    private func makeEditor(_ text: String) -> some View {
        EditorTextView(
            text: .constant(text),
            selectedDate: Date(),
            fontSize: 20,
            lineSpacing: 4,
            fontName: "",
            textColor: .primary,
            extraHorizontalInset: 0,
            isEditable: true,
            inputSoundSettings: EditorInputSoundSettings(mode: .custom, customSound: .typewriterSoft),
            healthKitSettings: HealthKitDataSettings(
                stepCount: false, walkingDistance: false, heartRate: false, sleepAnalysis: false,
                bodyMass: false, height: false, workouts: false
            )
        )
        .ignoresSafeArea(.container, edges: .vertical)
    }

    private func findTextView(in view: UIView) -> DiaryTextView? {
        (view as? DiaryTextView) ?? view.subviews.lazy.compactMap { findTextView(in: $0) }.first
    }

    private func show(_ text: String) async throws -> (UIWindow, UIHostingController<AnyView>, DiaryTextView) {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: AnyView(makeEditor(text)))
        window.rootViewController = UINavigationController(rootViewController: host)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))
        return (window, host, try #require(findTextView(in: host.view)))
    }

    @Test(arguments: ["", "短い日記\n二行目", long])
    func opensAtTop(text: String) async throws {
        let (window, _, textView) = try await show(text)
        defer { window.isHidden = true }
        #expect(textView.adjustedContentInset.top > 0)
        #expect(abs(textView.contentOffset.y + textView.adjustedContentInset.top) < 1)
        #expect(textView.text == text)
    }

    /// 長い日記の末尾から短い日記へ切り替えても、本文が見えること。
    @Test func switchingFromEndOfLongDiaryShowsShortDiary() async throws {
        let (window, host, textView) = try await show(Self.long)
        defer { window.isHidden = true }
        textView.setContentOffset(CGPoint(x: 0, y: 2500), animated: false)
        host.rootView = AnyView(makeEditor("短い日記"))
        try await Task.sleep(for: .milliseconds(300))
        #expect(textView.text == "短い日記")
        #expect(abs(textView.contentOffset.y + textView.adjustedContentInset.top) < 1)
    }
}

@MainActor
struct KeyboardToolbarTests {
    @Test(arguments: [402.0, 466, 951])
    func gapIsOutsideToolbar(width: CGFloat) async throws {
        let toolbar = UIToolbar()
        toolbar.items = [UIBarButtonItem(systemItem: .add)]
        let height = toolbar.sizeThatFits(CGSize(width: width, height: 0)).height
        let host = KeyboardToolbar.makeHost(for: toolbar)
        let view = try #require(host.view)
        let total = view.intrinsicContentSize.height
        // 標準値はシステムに任せるため、具体的な数値は固定しない。
        #expect(total > height)

        // SwiftUIの中身はウインドウに載って初めて配置されるので、実際に表示してから測る。
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        root.view.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: root.view.topAnchor),
            view.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
            view.widthAnchor.constraint(equalToConstant: width),
        ])
        window.layoutIfNeeded()
        for _ in 0..<20 where toolbar.window == nil || toolbar.bounds.width != width {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(toolbar.window === window)
        #expect(view.bounds.height == total)
        let frame = toolbar.convert(toolbar.bounds, to: view)
        #expect(frame.minX == 0 && frame.width == width)
        #expect(frame.minY == 0 && frame.height == height)
        #expect(frame.maxY < view.bounds.maxY)
    }
}
