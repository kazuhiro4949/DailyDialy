//
//  ListInsertion.swift
//  DailyDiary
//

import Foundation

/// 箇条書きなどの挿入位置の計算。
/// UITextViewの位置はUTF-16単位なので、絵文字でずれないようNSStringで扱う。
enum ListInsertion {
    static func isAtLineStart(in text: String, location: Int) -> Bool {
        let string = text as NSString
        let position = min(location, string.length)
        guard position > 0 else { return true }
        return string.substring(with: NSRange(location: position - 1, length: 1)) == "\n"
    }

    /// location より前の部分で、直近の改行以降のテキストを返す
    static func currentLinePrefix(in text: String, upTo location: Int) -> String {
        let string = text as NSString
        let head = string.substring(to: max(0, min(location, string.length))) as NSString
        let newline = head.range(of: "\n", options: .backwards)
        return newline.location == NSNotFound ? head as String : head.substring(from: NSMaxRange(newline))
    }

    /// 行テキストが "N. " 形式で始まっていれば N+1 を返す。そうでなければ nil
    static func nextListNumber(after lineText: String) -> Int? {
        guard let match = lineText.range(of: "^[0-9]+\\. ", options: .regularExpression),
              let number = Int(lineText[match].dropLast(2)),
              number < Int.max else {
            return nil
        }
        return number + 1
    }

    static func numberedItem(in text: String, location: Int) -> String {
        let atLineStart = isAtLineStart(in: text, location: location)
        // 行頭ならひとつ上の行、そうでなければ現在行の番号を引き継ぐ
        let line = currentLinePrefix(in: text, upTo: atLineStart ? location - 1 : location)
        return "\(atLineStart ? "" : "\n")\(nextListNumber(after: line) ?? 1). "
    }
}
