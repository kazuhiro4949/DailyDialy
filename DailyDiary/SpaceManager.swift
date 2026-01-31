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
    private let diarySpaceFolderName = "DiarySpace.diaryspace"
    private var pendingFolderURL: URL?

    init() {
        restoreBookmark()
    }

    func handlePickedFolder(_ folderURL: URL) {
        if folderURL.lastPathComponent == diarySpaceFolderName {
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
            return
        }
        defer { folderURL.stopAccessingSecurityScopedResource() }

        let spaceURL = folderURL.appendingPathComponent(diarySpaceFolderName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: spaceURL,
                withIntermediateDirectories: true
            )
            try saveBookmark(for: folderURL)
            self.scopeURL = folderURL
            self.spaceURL = spaceURL
        } catch {
            // Fail silently for MVP; UI can prompt again.
            alertMessage = "スペースの作成に失敗しました。別の場所を選んでください。"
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
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                try saveBookmark(for: restoredURL)
            }
            scopeURL = restoredURL
            if restoredURL.lastPathComponent == diarySpaceFolderName {
                spaceURL = restoredURL
            } else {
                spaceURL = restoredURL.appendingPathComponent(diarySpaceFolderName, isDirectory: true)
            }
        } catch {
            // If restore fails, leave spaceURL nil to re-prompt.
        }
    }

    private func saveBookmark(for url: URL) throws {
        let data = try url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    private func isInsideDiarySpace(_ url: URL) -> Bool {
        url.pathComponents.contains(diarySpaceFolderName)
    }
}
