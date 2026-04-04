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
        let textView = UITextView()
        textView.backgroundColor = .clear
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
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
        let leading = textView.leadingAnchor.constraint(equalTo: container.readableContentGuide.leadingAnchor, constant: CGFloat(extraHorizontalInset))
        let trailing = textView.trailingAnchor.constraint(equalTo: container.readableContentGuide.trailingAnchor, constant: -CGFloat(extraHorizontalInset))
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
        let accessoryContainer = KeyboardAccessoryContainerView(toolbar: toolbar)
        textView.inputAccessoryView = accessoryContainer
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.selectedDate = selectedDate
        context.coordinator.inputSoundSettings = inputSoundSettings
        context.coordinator.healthKitSettings = healthKitSettings
        guard let container = uiView as? ReadableTextContainerView,
              let textView = container.textView else { return }
        if textView.text != text {
            let offset = textView.contentOffset
            textView.text = text
            textView.contentOffset = offset
        }
        textView.isEditable = isEditable
        textView.isSelectable = isEditable
        textView.font = editorFont(size: fontSize)
        textView.textColor = UIColor(textColor)
        container.horizontalConstraints?.leading.constant = CGFloat(extraHorizontalInset)
        container.horizontalConstraints?.trailing.constant = -CGFloat(extraHorizontalInset)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        let font = editorFont(size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(textColor),
            .paragraphStyle: paragraphStyle
        ]
        let selectedRange = textView.selectedRange
        textView.textStorage.beginEditing()
        textView.textStorage.setAttributes(attributes, range: NSRange(location: 0, length: textView.textStorage.length))
        textView.textStorage.endEditing()
        textView.selectedRange = selectedRange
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

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text ?? ""
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            if shouldPlayKeyClick(for: range, replacementText: replacement) {
                InputClickSoundManager.shared.play(settings: inputSoundSettings)
            }
            guard replacement == "\n" else { return true }

            let linePrefix = currentLinePrefix(in: textView.text ?? "", upTo: range.location)

            if linePrefix.hasPrefix("- ") {
                let insertText = "\n- "
                textView.insertText(insertText)
                return false
            }

            if let nextNum = nextListNumberIfNumbered(from: linePrefix) {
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
            textView.insertText("\(prefix)\(timeString)")
        }

        @objc func insertNumberedBullet() {
            guard let textView, let text = textView.text else { return }
            let location = textView.selectedRange.location

            let atLineStart: Bool
            if location == 0 {
                atLineStart = true
            } else {
                let prevIndex = text.index(text.startIndex, offsetBy: location - 1)
                atLineStart = text[prevIndex] == "\n"
            }

            // 行頭ならひとつ上の行、そうでなければ現在行の先頭テキストを取得
            let refLine: String
            if atLineStart {
                refLine = location == 0 ? "" : currentLinePrefix(in: text, upTo: location - 1)
            } else {
                refLine = currentLinePrefix(in: text, upTo: location)
            }

            let nextNumber = nextListNumber(from: refLine)
            let prefix = atLineStart ? "" : "\n"
            textView.insertText("\(prefix)\(nextNumber). ")
        }

        /// position より前の部分で、直近の改行以降のテキストを返す
        private func currentLinePrefix(in text: String, upTo position: Int) -> String {
            guard position > 0 else { return "" }
            let endIndex = text.index(text.startIndex, offsetBy: min(position, text.count))
            let slice = String(text[..<endIndex])
            if let lastNewline = slice.range(of: "\n", options: .backwards) {
                return String(slice[lastNewline.upperBound...])
            }
            return slice
        }

        /// 行テキストが "N. " 形式で始まっていれば N+1、そうでなければ 1 を返す
        private func nextListNumber(from lineText: String) -> Int {
            nextListNumberIfNumbered(from: lineText) ?? 1
        }

        /// 行テキストが "N. " 形式で始まっていれば N+1 を返す。そうでなければ nil
        private func nextListNumberIfNumbered(from lineText: String) -> Int? {
            let pattern = "^(\\d+)\\. "
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: lineText, range: NSRange(lineText.startIndex..., in: lineText)),
                  let range = Range(match.range(at: 1), in: lineText),
                  let number = Int(lineText[range]) else {
                return nil
            }
            return number + 1
        }

        private func needsLeadingNewline(_ textView: UITextView) -> Bool {
            let location = textView.selectedRange.location
            guard location > 0, let text = textView.text else { return false }
            let index = text.index(text.startIndex, offsetBy: location - 1)
            return text[index] != "\n"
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
                popover.sourceView = textView
                popover.sourceRect = textView.bounds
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

/// ラッパービュー。readableContentGuideに制約してシステム任せでデバイスごとに適切な幅に。
private final class ReadableTextContainerView: UIView {
    weak var textView: UITextView?
    var horizontalConstraints: (leading: NSLayoutConstraint, trailing: NSLayoutConstraint)?
}

private final class KeyboardAccessoryContainerView: UIView {
    private let toolbar: UIToolbar
    private let bottomSpacing: CGFloat = 12

    init(toolbar: UIToolbar) {
        self.toolbar = toolbar
        super.init(frame: .zero)

        autoresizingMask = [.flexibleHeight]
        backgroundColor = .clear
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toolbar)

        NSLayoutConstraint.activate([
            toolbar.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbar.topAnchor.constraint(equalTo: topAnchor),
            toolbar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -bottomSpacing)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        let toolbarHeight = toolbar.intrinsicContentSize.height
        return CGSize(width: UIView.noIntrinsicMetric, height: toolbarHeight + bottomSpacing)
    }
}
