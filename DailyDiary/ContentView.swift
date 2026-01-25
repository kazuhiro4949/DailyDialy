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
    @StateObject private var diaryState: DiaryState
    private let calendarHeight: CGFloat = 320

    init() {
        _diaryState = StateObject(wrappedValue: DiaryState())
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text(diaryState.editorStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $diaryState.editorText)
                    .disabled(diaryState.selectedFileURL == nil)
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
            diaryState.refreshFiles(in: spaceManager.spaceURL, createIfMissing: true)
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            diaryState.refreshFiles(in: spaceManager.spaceURL, createIfMissing: true)
        }
        .onChange(of: diaryState.selectedDate) { _, _ in
            diaryState.persistSelectedDate()
        }
        .onChange(of: diaryState.selectedFileURL) { _, _ in
            diaryState.loadSelectedFile()
        }
        .onChange(of: diaryState.editorText) { _, _ in
            diaryState.saveEditorText()
        }
        .sheet(isPresented: $showNavigator) {
            NavigationStack {
                CalendarScreen(
                    spaceURL: spaceManager.spaceURL,
                    selectedDate: $diaryState.selectedDate,
                    selectedFiles: $diaryState.selectedFiles,
                    selectedFileStatus: $diaryState.selectedFileStatus,
                    selectedFileURL: $diaryState.selectedFileURL,
                    calendarHeight: calendarHeight,
                    onSelectDate: { date in
                        diaryState.handleDateSelection(date, spaceURL: spaceManager.spaceURL)
                    },
                    onCreate: { diaryState.createSelectedDateFile(in: spaceManager.spaceURL) },
                    onSelectToday: { diaryState.selectToday(spaceURL: spaceManager.spaceURL) },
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
    let onSelectToday: () -> Void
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
                    Button("今日へ") {
                        onSelectToday()
                    }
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
