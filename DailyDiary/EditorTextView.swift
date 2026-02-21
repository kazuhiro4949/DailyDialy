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
        return textView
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

        init(text: Binding<String>) {
            _text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text ?? ""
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
