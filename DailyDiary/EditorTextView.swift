//
//  EditorTextView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import SwiftUI
import UIKit

struct EditorTextView: UIViewRepresentable {
    @Binding var text: String
    let selectedDate: Date
    let fontSize: Double
    let lineSpacing: Double
    let fontName: String
    let textColor: Color
    let extraHorizontalInset: Double
    let isEditable: Bool
    let inputSoundSettings: EditorInputSoundSettings
    let healthKitSettings: HealthKitDataSettings

    func makeUIView(context: Context) -> UIView {
        let container = ReadableTextContainerView()
        let textView = DiaryTextView()
        textView.backgroundColor = .clear
        textView.isScrollEnabled = true
        // 短文でも下へドラッグでき、キーボードが指に追従して閉じる。
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        // 下の余白はDiaryTextViewが表示領域の高さに合わせる。
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.contentInset = .zero
        textView.scrollIndicatorInsets = .zero
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.delegate = context.coordinator
        context.coordinator.textView = textView
        context.coordinator.selectedDate = selectedDate
        context.coordinator.inputSoundSettings = inputSoundSettings
        container.addSubview(textView)
        container.textView = textView
        container.extraHorizontalInset = CGFloat(extraHorizontalInset)
        let leading = textView.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        let trailing = textView.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        container.horizontalConstraints = (leading, trailing)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            leading,
            trailing,
        ])
        setupAssistantItems(for: textView, coordinator: context.coordinator)
        return container
    }

    private func setupAssistantItems(for textView: UITextView, coordinator: Coordinator) {
        let bulletButton = UIBarButtonItem(
            image: UIImage(systemName: "list.bullet"),
            style: .plain,
            target: coordinator,
            action: #selector(Coordinator.insertBullet)
        )
        bulletButton.accessibilityLabel = "箇条書き"

        let numberedButton = UIBarButtonItem(
            image: UIImage(systemName: "list.number"),
            style: .plain,
            target: coordinator,
            action: #selector(Coordinator.insertNumberedBullet)
        )
        numberedButton.accessibilityLabel = "数値リスト"

        let healthButton = UIBarButtonItem(
            image: UIImage(systemName: "heart.fill"),
            style: .plain,
            target: coordinator,
            action: #selector(Coordinator.showHealthDataPicker)
        )
        healthButton.accessibilityLabel = "ヘルスケア"
        coordinator.healthButtonItem = healthButton

        let timestampButton = UIBarButtonItem(
            image: UIImage(systemName: "clock"),
            style: .plain,
            target: coordinator,
            action: #selector(Coordinator.insertTimestamp)
        )
        timestampButton.accessibilityLabel = "時刻"

        let toolbar = UIToolbar()
        toolbar.sizeToFit()
        toolbar.items = [
            bulletButton,
            numberedButton,
            healthButton,
            timestampButton,
        ]
        let host = KeyboardToolbar.makeHost(for: toolbar)
        coordinator.accessoryHost = host
        textView.inputAccessoryView = host.view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.selectedDate = selectedDate
        context.coordinator.inputSoundSettings = inputSoundSettings
        context.coordinator.healthKitSettings = healthKitSettings
        guard let container = uiView as? ReadableTextContainerView,
              let textView = container.textView else { return }
        let textWasReplaced = textView.text != text
        if textWasReplaced {
            let offset = textView.contentOffset
            textView.text = text
            // 大きさが決まる前に0を入れると、UIKitがその位置を保とうとして先頭の行がバーに隠れる。
            if textView.bounds.height > 0 { textView.contentOffset = offset }
        }
        textView.isEditable = isEditable
        textView.isSelectable = isEditable
        container.extraHorizontalInset = CGFloat(extraHorizontalInset)

        // 画面サイズの変更だけで本文を触ると変換中の文字や選択に影響するため、必要なときだけ装飾し直す。
        let style = TextStyle(fontName: fontName, fontSize: fontSize, lineSpacing: lineSpacing, color: UIColor(textColor))
        guard textWasReplaced || context.coordinator.appliedStyle != style else { return }
        // 長い日記から短い日記へ切り替えたとき、下の余白だけが見える状態にしない。装飾で高さが決まった後に合わせる。
        defer { if textWasReplaced { textView.scrollBackToText() } }
        context.coordinator.appliedStyle = style

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        let font = editorFont(size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: style.color,
            .paragraphStyle: paragraphStyle
        ]
        textView.font = font
        textView.textColor = style.color
        let selectedRange = textView.selectedRange
        textView.textStorage.beginEditing()
        textView.textStorage.setAttributes(attributes, range: NSRange(location: 0, length: textView.textStorage.length))
        textView.textStorage.endEditing()
        textView.selectedRange = selectedRange
        textView.typingAttributes = attributes
    }

    struct TextStyle: Equatable {
        let fontName: String
        let fontSize: Double
        let lineSpacing: Double
        let color: UIColor
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            text: $text,
            selectedDate: selectedDate,
            inputSoundSettings: inputSoundSettings,
            healthKitSettings: healthKitSettings
        )
    }

    private func editorFont(size: Double) -> UIFont {
        if let custom = UIFont(name: fontName, size: size) {
            return custom
        }
        return UIFont.systemFont(ofSize: size)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding var text: String
        weak var textView: UITextView?
        var healthButtonItem: UIBarButtonItem?
        /// inputAccessoryViewはviewしか保持しないため、こちらで保持する。
        var accessoryHost: UIViewController?
        var appliedStyle: TextStyle?
        /// ドラッグ開始時のキーボード上端(ウインドウ座標)
        private var keyboardTopAtDragStart: CGFloat?
        var selectedDate: Date
        var inputSoundSettings: EditorInputSoundSettings
        var healthKitSettings: HealthKitDataSettings

        init(
            text: Binding<String>,
            selectedDate: Date,
            inputSoundSettings: EditorInputSoundSettings,
            healthKitSettings: HealthKitDataSettings
        ) {
            _text = text
            self.selectedDate = selectedDate
            self.inputSoundSettings = inputSoundSettings
            self.healthKitSettings = healthKitSettings
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            keyboardTopAtDragStart = scrollView.isFirstResponder
                ? scrollView.convert(scrollView.bounds, to: nil).maxY
                : nil
        }

        /// Duoを開閉した後は、.interactiveで下げ切ったキーボードを指を離した時点でUIKitが戻してしまう。
        /// 十分に下げて離したときは、明示的に編集を終える。
        func scrollViewWillEndDragging(
            _ scrollView: UIScrollView,
            withVelocity velocity: CGPoint,
            targetContentOffset: UnsafeMutablePointer<CGPoint>
        ) {
            guard let top = keyboardTopAtDragStart, let window = scrollView.window else { return }
            keyboardTopAtDragStart = nil
            let pan = scrollView.panGestureRecognizer
            let pulled = pan.location(in: window).y - top
            let speed = pan.velocity(in: window).y
            let isPastHalf = pulled > (window.bounds.height - top) / 2
            if pulled > 0, speed >= 0, isPastHalf || speed > 300 {
                scrollView.resignFirstResponder()
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text ?? ""
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            if shouldPlayKeyClick(for: range, replacementText: replacement) {
                InputClickSoundManager.shared.play(settings: inputSoundSettings)
            }
            guard replacement == "\n" else { return true }

            let linePrefix = ListInsertion.currentLinePrefix(in: textView.text ?? "", upTo: range.location)

            if linePrefix.hasPrefix("- ") {
                let insertText = "\n- "
                textView.insertText(insertText)
                return false
            }

            if let nextNum = ListInsertion.nextListNumber(after: linePrefix) {
                textView.insertText("\n\(nextNum). ")
                return false
            }

            return true
        }

        private func shouldPlayKeyClick(for range: NSRange, replacementText replacement: String) -> Bool {
            if replacement.isEmpty {
                return range.length > 0
            }
            return true
        }

        @objc func insertBullet() {
            guard let textView else { return }
            let prefix = needsLeadingNewline(textView) ? "\n" : ""
            textView.insertText("\(prefix)- ")
        }

        @objc func insertTimestamp() {
            guard let textView else { return }
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let timeString = formatter.string(from: Date())
            let prefix = needsLeadingNewline(textView) ? "\n" : ""
            textView.insertText("\(prefix)\(timeString)\n")
        }

        @objc func insertNumberedBullet() {
            guard let textView else { return }
            textView.insertText(
                ListInsertion.numberedItem(in: textView.text ?? "", location: textView.selectedRange.location)
            )
        }

        private func needsLeadingNewline(_ textView: UITextView) -> Bool {
            !ListInsertion.isAtLineStart(in: textView.text ?? "", location: textView.selectedRange.location)
        }

        @objc func showHealthDataPicker() {
            guard let textView else { return }
            guard var vc = textView.window?.rootViewController else { return }
            while let presented = vc.presentedViewController {
                vc = presented
            }

            let alert = UIAlertController(
                title: "ヘルスケアデータ",
                message: "取得する日付を選択",
                preferredStyle: .actionSheet
            )
            alert.addAction(UIAlertAction(title: "当日", style: .default) { [weak self] _ in
                self?.insertHealthData(for: self?.selectedDate ?? Date())
            })
            alert.addAction(UIAlertAction(title: "前日", style: .default) { [weak self] _ in
                guard let date = self?.selectedDate,
                      let prev = Calendar.current.date(byAdding: .day, value: -1, to: date) else { return }
                self?.insertHealthData(for: prev)
            })
            alert.addAction(UIAlertAction(title: "キャンセル", style: .cancel))

            if let popover = alert.popoverPresentationController {
                if let healthButtonItem {
                    popover.barButtonItem = healthButtonItem
                } else {
                    popover.sourceView = textView
                    popover.sourceRect = textView.bounds
                }
            }

            vc.present(alert, animated: true)
        }

        private func insertHealthData(for date: Date) {
            guard let textView else { return }

            Task { @MainActor in
                do {
                    try await HealthKitManager.shared.requestAuthorization()
                } catch {}
                let result = await HealthKitManager.shared.fetchHealthData(settings: healthKitSettings, for: date)
                switch result {
                case .success(let lines):
                    let prefix = needsLeadingNewline(textView) ? "\n" : ""
                    let textToInsert = prefix + lines.joined(separator: "\n") + "\n"
                    textView.insertText(textToInsert)
                case .failure(let error):
                    showHealthErrorAlert(message: error.message)
                }
            }
        }

        private func showHealthErrorAlert(message: String) {
            guard let textView else { return }
            guard var vc = textView.window?.rootViewController else { return }
            while let presented = vc.presentedViewController {
                vc = presented
            }
            let alert = UIAlertController(title: "ヘルスケア", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            vc.present(alert, animated: true)
        }
    }
}

/// 既存のUIToolbarの外側に、キーボードとの隙間を付ける。
///
/// - 根拠: iOS 27.3(Duo / 17 Pro)の実測では、UIToolbarの直付けもSwiftUIの.keyboard配置も下の余白が0。
///   Apple DTSは代替に.safeAreaBar(edge: .bottom)を案内し、.keyboard配置の間隔はFB19279023で追跡中
///   (UIKitの不具合と認めたものではない)。 https://developer.apple.com/forums/thread/797250
/// - 値: 数値を省いたpaddingでシステムの標準値に任せる。
///   https://developer.apple.com/documentation/swiftui/view/padding(_:_:)
/// - safeAreaBarにしない理由: キーボードへの追従、編集中だけの表示、ヘルスケアのポップオーバー位置を保つため。
/// - 再検証・撤去: iOSの更新時にUIToolbarを直付けして確認し、標準で隙間が付いたらこのラッパーを外す(二重の余白を防ぐ)。
struct KeyboardToolbar: View {
    let toolbar: UIToolbar

    var body: some View {
        Representable(toolbar: toolbar)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom)
#if DEBUG
            .padding(.bottom, UITestSpace.extraKeyboardHeight)
#endif
    }

    static func makeHost(for toolbar: UIToolbar) -> UIHostingController<KeyboardToolbar> {
        let host = UIHostingController(rootView: KeyboardToolbar(toolbar: toolbar))
        host.sizingOptions = .intrinsicContentSize
        // 左右の安全領域はUIToolbar自身が避けるため、二重に適用しない。
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        return host
    }

    private struct Representable: UIViewRepresentable {
        let toolbar: UIToolbar

        func makeUIView(context: Context) -> UIToolbar { toolbar }
        func updateUIView(_ uiView: UIToolbar, context: Context) {}
    }
}

/// 本文の下に、表示領域の高さに相当する余白を持つテキストビュー。末尾の行も画面の上までスクロールできる。
///
/// 余白は表示領域の高さから1行分を引く。最下部でも末尾の行が上端に残り、画面が空白だけにならない。
/// 日本語の代替フォントや行間で実際の行はlineHeightより高くなるため、1.5倍を1行分とみなす。
/// contentInset.bottomは使わない。UIKitがカーソルを見せる範囲から除くため、入力のたびに行が上端へ飛んでしまう。
/// textContainerInset.bottomなら余白も本文と同じスクロール範囲として扱われ、本文の文字列も変わらない。
final class DiaryTextView: UITextView {
    /// ナビゲーションバーなどに隠れない部分の高さ
    private var visibleHeight: CGFloat {
        max(0, bounds.height - adjustedContentInset.top - adjustedContentInset.bottom)
    }

    /// 余白を除いた、本文の下端。contentSizeは画面外の行の推定値を含むため使わない。
    private var textBottom: CGFloat {
        caretRect(for: endOfDocument).maxY
    }

    override func layoutSubviews() {
        updateBottomSpace()
        super.layoutSubviews()
    }

    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        updateBottomSpace()
    }

    private func updateBottomSpace() {
        // スクロール中も呼ばれるため、高さが変わったときだけ設定する。
        let space = max(0, visibleHeight - (font?.lineHeight ?? 0) * 1.5)
        guard abs(textContainerInset.bottom - space) > 0.5 else { return }
        textContainerInset.bottom = space
    }

    /// 末尾が改行のとき、UIKitは最後の行から余白の下端までを見せようとして最下部へ飛ぶ。本文の範囲だけを見せる。
    override func scrollRectToVisible(_ rect: CGRect, animated: Bool) {
        var rect = rect
        if rect.minY < textBottom, rect.maxY > textBottom {
            rect.size.height = textBottom - rect.minY
        }
        super.scrollRectToVisible(rect, animated: animated)
    }

    // MARK: 開閉時のフォーカス

    /// いまの処理の中でフォーカスが外れたか
    private var hasJustResigned = false
    private var restoresFocusOnReturn = false

    override func resignFirstResponder() -> Bool {
        let wasFirstResponder = isFirstResponder
        let result = super.resignFirstResponder()
        if wasFirstResponder, result {
            hasJustResigned = true
            DispatchQueue.main.async { [weak self] in self?.hasJustResigned = false }
        }
        return result
    }

    /// Duoの開閉では、NavigationSplitViewが日記の画面をウインドウから外してすぐ付け直す。
    /// 外れた時点でフォーカスが失われ、システムが戻さないことがあるため、付け直されたら自分で戻す。
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            guard hasJustResigned else { return }
            restoresFocusOnReturn = true
            // 付け直しは数十ミリ秒で終わる。後から別の理由で表示されたときはキーボードを出さない。
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.restoresFocusOnReturn = false
            }
        } else if restoresFocusOnReturn {
            DispatchQueue.main.async { [weak self] in self?.restoreFocus() }
        }
    }

    private func restoreFocus() {
        guard restoresFocusOnReturn, let window else { return }
        restoresFocusOnReturn = false
        // カレンダーや設定が開いたときは、その上にキーボードを出さない。
        guard !isFirstResponder, isEditable, window.rootViewController?.presentedViewController == nil else { return }
        becomeFirstResponder()
    }

    /// 余白まで進んでいたら、本文の末尾が表示領域の下端に来る位置(短文なら先頭)まで戻す。
    func scrollBackToText() {
        guard bounds.height > 0 else { return }
        if let textLayoutManager {
            textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)
        }
        layoutIfNeeded()
        let top = -adjustedContentInset.top
        let limit = max(top, textBottom - visibleHeight + top)
        if contentOffset.y > limit {
            setContentOffset(CGPoint(x: contentOffset.x, y: limit), animated: false)
        }
    }
}

/// ラッパービュー。幅に応じて左右の余白を決め、大きさが変わっても見ていた位置を保つ。
final class ReadableTextContainerView: UIView {
    weak var textView: DiaryTextView?
    var horizontalConstraints: (leading: NSLayoutConstraint, trailing: NSLayoutConstraint)?
    var extraHorizontalInset: CGFloat = 0 {
        didSet {
            if extraHorizontalInset != oldValue { setNeedsLayout() }
        }
    }

    private enum ScrollAnchor {
        case top
        case caret(wasAtTop: Bool)
        case text(UITextPosition)
    }

    private var laidOutSize: CGSize = .zero

    override func layoutSubviews() {
        // この時点のtextViewはまだ変更前の大きさなので、見ていた位置を記録できる。
        // ドラッグでキーボードを閉じる間は高さだけが変わる。指の動きを優先し、位置を戻さない。
        let isScrolling = textView.map { $0.isDragging || $0.isDecelerating } ?? false
        let isDraggingKeyboard = isScrolling && laidOutSize.width == bounds.width
        let needsRestore = laidOutSize != .zero && laidOutSize != bounds.size && !isDraggingKeyboard
        let anchor = needsRestore ? currentAnchor() : nil
        laidOutSize = bounds.size

        super.layoutSubviews()
        updateHorizontalInset()

        guard let anchor else { return }
        restore(anchor)
        // キーボードなどの余白はこのレイアウトの後に確定するため、もう一度合わせる。
        DispatchQueue.main.async { [weak self] in
            self?.restore(anchor)
        }
    }

    private func updateHorizontalInset() {
        guard bounds.width > 0, let constraints = horizontalConstraints else { return }
        let guide = readableContentGuide.layoutFrame
        let inset = AdaptiveLayout.editorInset(
            containerWidth: bounds.width,
            systemInset: max(0, (bounds.width - guide.width) / 2),
            userInset: extraHorizontalInset,
            isPad: traitCollection.userInterfaceIdiom == .pad
        )
        guard constraints.leading.constant != inset else { return }
        constraints.leading.constant = inset
        constraints.trailing.constant = -inset
        super.layoutSubviews()
    }

    private func visibleRect(of textView: UITextView) -> CGRect {
        textView.bounds.inset(by: textView.adjustedContentInset)
    }

    private func caretRect(in textView: UITextView) -> CGRect? {
        guard let end = textView.selectedTextRange?.end else { return nil }
        let rect = textView.caretRect(for: end)
        return rect.isNull || rect.isInfinite ? nil : rect
    }

    private func currentAnchor() -> ScrollAnchor? {
        guard let textView else { return nil }
        let visible = visibleRect(of: textView)
        let isAtTop = visible.minY <= 1
        if textView.isFirstResponder, let caret = caretRect(in: textView), caret.intersects(visible) {
            return .caret(wasAtTop: isAtTop)
        }
        if isAtTop { return .top }
        // 上端が行の境目にあるとき前の行を拾わないよう、半行ぶん下を基準にする。
        let halfLine = (textView.font?.lineHeight ?? 20) / 2
        return textView.closestPosition(to: CGPoint(x: 0, y: visible.minY + halfLine)).map(ScrollAnchor.text)
    }

    private func restore(_ anchor: ScrollAnchor) {
        guard let textView else { return }
        // 画面外の行の高さは推定値なので、折り返しを確定させてから位置を求める。
        if let layoutManager = textView.textLayoutManager {
            layoutManager.ensureLayout(for: layoutManager.documentRange)
        }
        textView.layoutIfNeeded()
        let insets = textView.adjustedContentInset
        var visible = visibleRect(of: textView)
        var offsetY = textView.contentOffset.y
        switch anchor {
        case .top:
            offsetY = -insets.top
        case .caret(let wasAtTop):
            guard let caret = caretRect(in: textView) else { return }
            if wasAtTop {
                // 先頭を見ていたなら、カーソルが隠れない限り先頭のままにする。
                offsetY = -insets.top
                visible.origin.y = 0
            }
            if caret.maxY > visible.maxY {
                offsetY += caret.maxY - visible.maxY
            } else if !wasAtTop, caret.minY < visible.minY {
                offsetY -= visible.minY - caret.minY
            }
        case .text(let position):
            offsetY += textView.caretRect(for: position).minY - visible.minY
            let bottom = textView.contentSize.height + insets.bottom - textView.bounds.height
            offsetY = max(-insets.top, min(offsetY, bottom))
        }
        if abs(offsetY - textView.contentOffset.y) > 0.5 {
            textView.setContentOffset(CGPoint(x: textView.contentOffset.x, y: offsetY), animated: false)
        }
    }
}
