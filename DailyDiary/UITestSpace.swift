//
//  UITestSpace.swift
//  DailyDiary
//

#if DEBUG
import Foundation

/// UIテスト専用の保存先。一時フォルダだけを使い、保存済みのブックマークには触れない。
enum UITestSpace {
    /// 実機の分割キーボードはシミュレータより高いので、UIテストではその分を足して同じ狭さを作る。
    static let extraKeyboardHeight = ProcessInfo.processInfo.environment["UITEST_EXTRA_KEYBOARD_HEIGHT"]
        .flatMap(Double.init).map { CGFloat($0) } ?? 0

    static func makeIfRequested() -> URL? {
        guard let seed = ProcessInfo.processInfo.environment["UITEST_DIARY_SEED"] else { return nil }
        let space = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITest-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(SpaceManager.diarySpaceFolderName, isDirectory: true)
        guard let fileURL = DiaryFileManager.createNextDiaryFile(for: Date(), in: space) else { return nil }
        try? seed.write(to: fileURL, atomically: true, encoding: .utf8)
        // 前回のテストで選んだ表示を引き継がない。
        UserDefaults.standard.removeObject(forKey: CalendarDisplayMode.storageKey)
        let pastDays = ProcessInfo.processInfo.environment["UITEST_DIARY_PAST_DAYS"] ?? ""
        for days in pastDays.split(separator: ",").compactMap({ Int($0) }) {
            guard let date = Calendar.current.date(byAdding: .day, value: -days, to: Date()),
                  let url = DiaryFileManager.createNextDiaryFile(for: date, in: space) else { continue }
            try? "\(days)日前の日記です。\n\n二行目には、少し長めの文章を書いて折り返しと省略を確かめます。\n三行目".write(to: url, atomically: true, encoding: .utf8)
        }
        return space
    }
}
#endif
