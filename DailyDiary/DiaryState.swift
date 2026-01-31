//
//  DiaryState.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import Combine
import Foundation

@MainActor
final class DiaryState: ObservableObject {
    @Published var selectedDate: Date
    @Published var selectedFiles: [URL] = []
    @Published var selectedFileStatus: String = "未作成"
    @Published var selectedFileURL: URL?
    @Published var editorText: String = ""
    @Published var editorStatus: String = "ファイル未選択"
    @Published var alertMessage: String?

    private static let selectedDateKey = "SelectedDate"

    init() {
        if let savedDate = UserDefaults.standard.object(forKey: Self.selectedDateKey) as? Date {
            let today = Calendar.current.startOfDay(for: Date())
            selectedDate = min(savedDate, today)
        } else {
            selectedDate = Date()
        }
    }

    func refreshFiles(in spaceURL: URL?, createIfMissing: Bool) {
        guard let spaceURL else {
            selectedFiles = []
            selectedFileStatus = "保存先未選択"
            selectedFileURL = nil
            alertMessage = "保存先が選択されていません。"
            return
        }
        if createIfMissing {
            if let createdURL = DiaryFileManager.createNextDiaryFile(for: selectedDate, in: spaceURL) {
                selectedFileStatus = "作成: \(createdURL.lastPathComponent)"
                selectedFileURL = createdURL
            } else {
                selectedFileStatus = "作成失敗"
                alertMessage = "ファイルの作成に失敗しました。"
            }
        }
        selectedFiles = DiaryFileManager.listDiaryFiles(for: selectedDate, in: spaceURL)
        if selectedFiles.isEmpty {
            selectedFileStatus = "ファイルなし"
            selectedFileURL = nil
        } else if selectedFileURL == nil || !selectedFiles.contains(selectedFileURL!) {
            selectedFileURL = selectedFiles.first
        }
    }

    func createSelectedDateFile(in spaceURL: URL?) {
        guard let spaceURL else {
            alertMessage = "保存先が選択されていません。"
            return
        }
        guard let createdURL = DiaryFileManager.createNextDiaryFile(for: selectedDate, in: spaceURL) else {
            selectedFileStatus = "作成失敗"
            alertMessage = "ファイルの作成に失敗しました。"
            return
        }
        selectedFileURL = createdURL
        saveEditorText(in: spaceURL)
        refreshFiles(in: spaceURL, createIfMissing: false)
    }

    func handleDateSelection(_ date: Date, spaceURL: URL?) {
        selectedDate = date
        persistSelectedDate()
        refreshFiles(in: spaceURL, createIfMissing: false)
        if selectedFiles.isEmpty {
            editorText = ""
            editorStatus = "ファイル未選択"
        }
    }

    func selectToday(spaceURL: URL?) {
        selectedDate = Date()
        persistSelectedDate()
        refreshFiles(in: spaceURL, createIfMissing: false)
        if selectedFiles.isEmpty {
            editorText = ""
            editorStatus = "ファイル未選択"
        }
    }

    func goToPreviousDay(spaceURL: URL?) {
        guard let previous = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) else {
            return
        }
        selectedDate = previous
        persistSelectedDate()
        refreshFiles(in: spaceURL, createIfMissing: true)
    }

    func goToNextDay(spaceURL: URL?) {
        guard let next = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) else {
            return
        }
        let today = Calendar.current.startOfDay(for: Date())
        guard next <= today else {
            return
        }
        selectedDate = next
        persistSelectedDate()
        refreshFiles(in: spaceURL, createIfMissing: true)
    }

    func loadSelectedFile() {
        guard let selectedFileURL else {
            editorText = ""
            editorStatus = "ファイル未選択"
            return
        }
        editorStatus = selectedFileURL.lastPathComponent
        let didStart = selectedFileURL.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                selectedFileURL.stopAccessingSecurityScopedResource()
            }
        }
        if let data = try? Data(contentsOf: selectedFileURL),
           let text = String(data: data, encoding: .utf8) {
            editorText = text
        } else {
            editorText = ""
            alertMessage = "ファイルの読み込みに失敗しました。"
        }
    }

    func saveEditorText(in spaceURL: URL?) {
        guard let selectedFileURL else {
            return
        }
        let didStart = selectedFileURL.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                selectedFileURL.stopAccessingSecurityScopedResource()
            }
        }
        do {
            try editorText.write(to: selectedFileURL, atomically: true, encoding: .utf8)
            editorStatus = selectedFileURL.lastPathComponent
        } catch {
            editorStatus = "保存に失敗しました"
            alertMessage = "保存に失敗しました。保存先を確認してください。"
        }
    }

    func persistSelectedDate() {
        UserDefaults.standard.set(selectedDate, forKey: Self.selectedDateKey)
    }

    func removeEmptySelectedFile(in spaceURL: URL?) {
        guard let selectedFileURL else {
            return
        }
        let trimmed = editorText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty else {
            return
        }
        let didStart = selectedFileURL.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                selectedFileURL.stopAccessingSecurityScopedResource()
            }
        }
        do {
            try FileManager.default.removeItem(at: selectedFileURL)
            editorText = ""
            editorStatus = "ファイル未選択"
            refreshFiles(in: spaceURL, createIfMissing: false)
        } catch {
            alertMessage = "空のファイル削除に失敗しました。"
        }
    }

    func persistCurrentEntryIfNeeded(in spaceURL: URL?) {
        guard let spaceURL else {
            alertMessage = "保存先が選択されていません。"
            return
        }
        let trimmed = editorText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        if selectedFileURL == nil {
            guard let createdURL = DiaryFileManager.createNextDiaryFile(for: selectedDate, in: spaceURL) else {
                alertMessage = "ファイルの作成に失敗しました。"
                return
            }
            selectedFileURL = createdURL
        }
        saveEditorText(in: spaceURL)
        refreshFiles(in: spaceURL, createIfMissing: false)
    }

}
