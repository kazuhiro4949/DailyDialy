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
    let fontSize: Double
    let lineSpacing: Double
    let fontName: String
    let textColor: Color
    let extraHorizontalInset: Double
    let isEditable: Bool

    func makeUIView(context: Context) -> UITextView {
        let textView = ReadableTextView()
        textView.backgroundColor = .clear
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.contentInset = .zero
        textView.scrollIndicatorInsets = textView.textContainerInset
        textView.delegate = context.coordinator
        context.coordinator.textView = textView
        setupAssistantItems(for: textView, coordinator: context.coordinator)
        return textView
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

        let timestampButton = UIBarButtonItem(
            image: UIImage(systemName: "clock"),
            style: .plain,
            target: coordinator,
            action: #selector(Coordinator.insertTimestamp)
        )
        timestampButton.accessibilityLabel = "時刻"

        let group = UIBarButtonItemGroup(
            barButtonItems: [bulletButton, numberedButton, timestampButton],
            representativeItem: nil
        )
        textView.inputAssistantItem.leadingBarButtonGroups = [group]
        textView.inputAssistantItem.trailingBarButtonGroups = []
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            let offset = uiView.contentOffset
            uiView.text = text
            uiView.contentOffset = offset
        }
        uiView.isEditable = isEditable
        uiView.isSelectable = isEditable
        uiView.font = editorFont(size: fontSize)
        uiView.textColor = UIColor(textColor)
        if let readable = uiView as? ReadableTextView {
            readable.extraHorizontalInset = CGFloat(extraHorizontalInset)
            readable.setNeedsLayout()
        }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        let font = editorFont(size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(textColor),
            .paragraphStyle: paragraphStyle
        ]
        let selectedRange = uiView.selectedRange
        uiView.textStorage.beginEditing()
        uiView.textStorage.setAttributes(attributes, range: NSRange(location: 0, length: uiView.textStorage.length))
        uiView.textStorage.endEditing()
        uiView.selectedRange = selectedRange
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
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

        init(text: Binding<String>) {
            _text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text ?? ""
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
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
    }
}

private final class ReadableTextView: UITextView {
    var extraHorizontalInset: CGFloat = 0
    private let minContentWidth: CGFloat = 200

    override func layoutSubviews() {
        super.layoutSubviews()
        let readableFrame = readableContentGuide.layoutFrame
        let horizontalInset = max(16, (bounds.width - readableFrame.width) / 2)
        let verticalInset = max(16, (bounds.height - readableFrame.height) / 2)
        let maxInset = max(16, (bounds.width - minContentWidth) / 2)
        let adjustedHorizontal = min(horizontalInset + extraHorizontalInset, maxInset)
        let newInsets = UIEdgeInsets(
            top: verticalInset,
            left: adjustedHorizontal,
            bottom: verticalInset,
            right: adjustedHorizontal
        )
        if textContainerInset != newInsets {
            textContainerInset = newInsets
            scrollIndicatorInsets = .zero
        }
    }
}
