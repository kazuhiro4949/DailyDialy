//
//  SpaceManager.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import Combine
import Foundation

@MainActor
final class SpaceManager: ObservableObject {
    @Published private(set) var spaceURL: URL?
    @Published private(set) var scopeURL: URL?
    @Published var alertMessage: String?
    @Published var confirmMessage: String?

    private let bookmarkKey = "DiarySpaceBookmark"
    /// 既存の日記の保存先。変更すると過去の日記が見えなくなる。
    static let diarySpaceFolderName = "DiarySpace.diaryspace"
    private var pendingFolderURL: URL?

    init() {
#if DEBUG
        if let testSpace = UITestSpace.makeIfRequested() {
            scopeURL = testSpace
            spaceURL = testSpace
            return
        }
#endif
        restoreBookmark()
    }

    func handlePickedFolder(_ folderURL: URL) {
        if folderURL.lastPathComponent == Self.diarySpaceFolderName {
            guard folderURL.startAccessingSecurityScopedResource() else {
                return
            }
            defer { folderURL.stopAccessingSecurityScopedResource() }
            do {
                try saveBookmark(for: folderURL)
                self.scopeURL = folderURL
                self.spaceURL = folderURL
            } catch {
                alertMessage = "スペースの作成に失敗しました。別の場所を選んでください。"
            }
            return
        }
        if isInsideDiarySpace(folderURL) {
            pendingFolderURL = folderURL
            confirmMessage = "DiarySpace 内が選択されています。この場所に作成してもよいですか？"
            return
        }
        guard folderURL.startAccessingSecurityScopedResource() else {
            alertMessage = "選択したフォルダへのアクセス権が取得できませんでした。"
            return
        }
        defer { folderURL.stopAccessingSecurityScopedResource() }
        if !FileManager.default.isWritableFile(atPath: folderURL.path) {
            alertMessage = "選択したフォルダに書き込み権限がありません。別の場所を選んでください。"
            return
        }

        let spaceURL = folderURL.appendingPathComponent(Self.diarySpaceFolderName, isDirectory: true)
        do {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: spaceURL.path, isDirectory: &isDirectory) {
                guard isDirectory.boolValue else {
                    alertMessage = "同名のファイルが存在します。別の場所を選んでください。"
                    return
                }
                try saveBookmark(for: folderURL)
                self.scopeURL = folderURL
                self.spaceURL = spaceURL
                return
            }
            try FileManager.default.createDirectory(
                at: spaceURL,
                withIntermediateDirectories: true
            )
            try saveBookmark(for: folderURL)
            self.scopeURL = folderURL
            self.spaceURL = spaceURL
        } catch {
            // Fail silently for MVP; UI can prompt again.
            alertMessage = "スペースの作成に失敗しました: \(error.localizedDescription)"
        }
    }

    func confirmPendingFolderSelection() {
        guard let folderURL = pendingFolderURL else {
            return
        }
        pendingFolderURL = nil
        confirmMessage = nil
        handlePickedFolder(folderURL)
    }

    func cancelPendingFolderSelection() {
        pendingFolderURL = nil
        confirmMessage = nil
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else {
            return
        }
        var isStale = false
        do {
            let restoredURL = try URL(
                resolvingBookmarkData: data,
                options: bookmarkResolveOptions(),
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                try saveBookmark(for: restoredURL)
            }
            scopeURL = restoredURL
            if restoredURL.lastPathComponent == Self.diarySpaceFolderName {
                spaceURL = restoredURL
            } else {
                spaceURL = restoredURL.appendingPathComponent(Self.diarySpaceFolderName, isDirectory: true)
            }
        } catch {
            // If restore fails, leave spaceURL nil to re-prompt.
        }
    }

    private func saveBookmark(for url: URL) throws {
        let data = try url.bookmarkData(options: bookmarkSaveOptions(), includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    private func bookmarkSaveOptions() -> URL.BookmarkCreationOptions {
#if targetEnvironment(macCatalyst)
        return [.withSecurityScope]
#else
        // MacでiPad版を動かすと、最小形式ではフォルダへのアクセス権を保存できない。
        return ProcessInfo.processInfo.isiOSAppOnMac ? [] : [.minimalBookmark]
#endif
    }

    private func bookmarkResolveOptions() -> URL.BookmarkResolutionOptions {
#if targetEnvironment(macCatalyst)
        return [.withoutUI, .withSecurityScope]
#else
        return [.withoutUI]
#endif
    }

    private func isInsideDiarySpace(_ url: URL) -> Bool {
        url.pathComponents.contains(Self.diarySpaceFolderName)
    }
}
