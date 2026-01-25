//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI

struct ContentView: View {
    @State private var showSpacePicker = false
    @State private var showNavigator = false
    @StateObject private var spaceManager = SpaceManager()
    @State private var selectedDate = Date()
    @State private var selectedFiles: [URL] = []
    @State private var selectedFileStatus: String = "未作成"
    @State private var selectedFileURL: URL?
    @State private var editorText: String = ""
    @State private var editorStatus: String = "ファイル未選択"
    private let calendarHeight: CGFloat = 320

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text(editorStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $editorText)
                    .disabled(selectedFileURL == nil)
            }
            .padding(.vertical, 8)
            .navigationTitle("エディタ")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showNavigator = true
                    } label: {
                        Image(systemName: "calendar")
                    }
                }
            }
        }
        .onAppear {
            refreshFiles(for: selectedDate, createIfMissing: true)
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            refreshFiles(for: selectedDate, createIfMissing: true)
        }
        .onChange(of: selectedFileURL) { _, _ in
            loadSelectedFile()
        }
        .onChange(of: editorText) { _, _ in
            saveEditorText()
        }
        .sheet(isPresented: $showNavigator) {
            NavigationStack {
                CalendarScreen(
                    spaceURL: spaceManager.spaceURL,
                    selectedDate: $selectedDate,
                    selectedFiles: $selectedFiles,
                    selectedFileStatus: $selectedFileStatus,
                    selectedFileURL: $selectedFileURL,
                    calendarHeight: calendarHeight,
                    onSelectDate: handleDateSelection,
                    onCreate: createSelectedDateFile,
                    onSelectFolder: { showSpacePicker = true },
                    showSpacePicker: $showSpacePicker,
                    onPickFolder: { spaceManager.handlePickedFolder($0) }
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完了") {
                            showNavigator = false
                        }
                    }
                }
            }
        }
        .alert("確認", isPresented: Binding(
            get: { spaceManager.confirmMessage != nil },
            set: { isPresented in
                if !isPresented {
                    spaceManager.cancelPendingFolderSelection()
                }
            }
        )) {
            Button("作成", role: .none) {
                spaceManager.confirmPendingFolderSelection()
            }
            Button("キャンセル", role: .cancel) {
                spaceManager.cancelPendingFolderSelection()
            }
        } message: {
            Text(spaceManager.confirmMessage ?? "")
        }
        .alert("保存先", isPresented: Binding(
            get: { spaceManager.alertMessage != nil },
            set: { isPresented in
                if !isPresented {
                    spaceManager.alertMessage = nil
                }
            }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(spaceManager.alertMessage ?? "")
        }
    }

    private func refreshFiles(for date: Date, createIfMissing: Bool) {
        guard let spaceURL = spaceManager.spaceURL else {
            selectedFiles = []
            selectedFileStatus = "保存先未選択"
            selectedFileURL = nil
            return
        }
        if createIfMissing {
            if let createdURL = DiaryFileManager.createNextDiaryFile(for: date, in: spaceURL) {
                selectedFileStatus = "作成: \(createdURL.lastPathComponent)"
                selectedFileURL = createdURL
            } else {
                selectedFileStatus = "作成失敗"
            }
        }
        selectedFiles = DiaryFileManager.listDiaryFiles(for: date, in: spaceURL)
        if selectedFiles.isEmpty {
            selectedFileStatus = "ファイルなし"
            selectedFileURL = nil
        } else if selectedFileURL == nil || !selectedFiles.contains(selectedFileURL!) {
            selectedFileURL = selectedFiles.first
        }
    }

    private func createSelectedDateFile() {
        refreshFiles(for: selectedDate, createIfMissing: true)
    }

    private func handleDateSelection(_ date: Date) {
        selectedDate = date
        refreshFiles(for: date, createIfMissing: true)
    }

    private func loadSelectedFile() {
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
        }
    }

    private func saveEditorText() {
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
        }
    }
}

private struct CalendarScreen: View {
    let spaceURL: URL?
    @Binding var selectedDate: Date
    @Binding var selectedFiles: [URL]
    @Binding var selectedFileStatus: String
    @Binding var selectedFileURL: URL?
    let calendarHeight: CGFloat
    let onSelectDate: (Date) -> Void
    let onCreate: () -> Void
    let onSelectFolder: () -> Void
    @Binding var showSpacePicker: Bool
    let onPickFolder: (URL) -> Void
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        List {
            Section("カレンダー") {
                CalendarView(selectedDate: $selectedDate, maxDate: Date()) { date in
                    onSelectDate(date)
                }
                .frame(height: calendarHeight)
            }
            Section("スペース") {
                Button {
                    onSelectFolder()
                } label: {
                    HStack {
                        Image(systemName: "folder")
                        Text(spaceURL?.deletingLastPathComponent().lastPathComponent ?? "スペース未選択")
                    }
                }
            }
            Section("ファイル") {
                HStack {
                    Text(Self.dateFormatter.string(from: selectedDate))
                    Spacer()
                    Button("作成") {
                        onCreate()
                    }
                    .disabled(spaceURL == nil)
                }
                Text(selectedFileStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(selectedFiles, id: \.self) { fileURL in
                    Button {
                        selectedFileURL = fileURL
                    } label: {
                        HStack {
                            Text(fileURL.lastPathComponent)
                            Spacer()
                            if selectedFileURL == fileURL {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Calendar")
        .fullScreenCover(isPresented: $showSpacePicker) {
            DocumentPickerView(
                initialDirectory: spaceURL?.deletingLastPathComponent()
            ) { pickedURL in
                if let pickedURL {
                    onPickFolder(pickedURL)
                }
                showSpacePicker = false
            }
        }
    }
}

#Preview {
    ContentView()
}
