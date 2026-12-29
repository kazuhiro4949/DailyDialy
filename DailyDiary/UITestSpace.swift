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
        return space
    }
}
#endif
