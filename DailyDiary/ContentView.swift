//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI
import UIKit
#if targetEnvironment(macCatalyst)
import AppKit
#endif

struct ContentView: View {
    @State private var showSpacePicker = false
    @State private var showNavigator = false
    @State private var showEditorSettings = false
    @StateObject private var spaceManager = SpaceManager()
    @StateObject private var diaryState: DiaryState
    @State private var calendarHeight: CGFloat = 0
    @State private var editorFontSize: Double = 24
    @State private var editorLineSpacing: Double = 4
    @State private var editorTextColor: Color = .primary
    @State private var editorBackgroundColor: Color = .clear

    private var editorTitle: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter.string(from: diaryState.selectedDate)
    }

    init() {
        _diaryState = StateObject(wrappedValue: DiaryState())
    }

    var body: some View {
        editorScreen
        .sheet(isPresented: $showEditorSettings) {
            EditorSettingsView(
                fontSize: $editorFontSize,
                lineSpacing: $editorLineSpacing,
                textColor: $editorTextColor,
                backgroundColor: $editorBackgroundColor
            )
        }
        .onAppear {
            diaryState.refreshFiles(in: spaceManager.spaceURL, createIfMissing: false)
            applyNavigationTitleColor()
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            diaryState.refreshFiles(in: spaceManager.spaceURL, createIfMissing: false)
        }
        .onChange(of: editorTextColor) { _, _ in
            applyNavigationTitleColor()
        }
        .onChange(of: diaryState.selectedDate) { _, _ in
            applyNavigationTitleColor()
        }
        .onChange(of: diaryState.selectedDate) { _, _ in
            diaryState.persistSelectedDate()
        }
        .onChange(of: diaryState.selectedFileURL) { _, _ in
            diaryState.loadSelectedFile()
        }
        .onChange(of: diaryState.editorText) { _, _ in
            diaryState.saveEditorText(in: spaceManager.spaceURL)
        }
        .sheet(isPresented: $showNavigator) {
            calendarSheet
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
        .alert("エラー", isPresented: Binding(
            get: { diaryState.alertMessage != nil },
            set: { isPresented in
                if !isPresented {
                    diaryState.alertMessage = nil
                }
            }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(diaryState.alertMessage ?? "")
        }
    }

    private var editorScreen: some View {
        NavigationStack {
            ZStack {
                editorBackgroundColor
                    .ignoresSafeArea()
                    .foregroundStyle(editorTextColor)
                VStack(alignment: .leading, spacing: 8) {
                    EditorTextView(
                        text: $diaryState.editorText,
                        fontSize: editorFontSize,
                        lineSpacing: editorLineSpacing,
                        textColor: editorTextColor,
                        isEditable: true
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(.vertical, 8)
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(editorTitle)
                        .foregroundStyle(editorTextColor)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL)
                        showNavigator = true
                    } label: {
                        Image(systemName: "calendar")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        Button {
                            diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL)
                            diaryState.goToPreviousDay(spaceURL: spaceManager.spaceURL)
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        Button {
                            diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL)
                            diaryState.goToNextDay(spaceURL: spaceManager.spaceURL)
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(Calendar.current.startOfDay(for: diaryState.selectedDate) >= Calendar.current.startOfDay(for: Date()))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showEditorSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
        }
    }

    private var calendarSheet: some View {
        NavigationStack {
            CalendarScreen(
                spaceURL: spaceManager.spaceURL,
                selectedDate: $diaryState.selectedDate,
                selectedFileStatus: $diaryState.selectedFileStatus,
                selectedFileURL: $diaryState.selectedFileURL,
                calendarHeight: $calendarHeight,
                onSelectDate: { date in
                    diaryState.handleDateSelection(date, spaceURL: spaceManager.spaceURL)
                },
                diaryCountProvider: diaryCountProvider,
                onSelectToday: { diaryState.selectToday(spaceURL: spaceManager.spaceURL) },
                onSelectFolder: { showSpacePicker = true },
                showSpacePicker: $showSpacePicker,
                onPickFolder: { spaceManager.handlePickedFolder($0) }
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") {
                        diaryState.createSelectedDateFile(in: spaceManager.spaceURL)
                        showNavigator = false
                    }
                }
            }
        }
    }

    private var diaryCountProvider: (Date) -> Int {
        { date in
            guard let spaceURL = spaceManager.spaceURL else {
                return 0
            }
            return DiaryFileManager.listDiaryFiles(for: date, in: spaceURL).count
        }
    }

    private func applyNavigationTitleColor() {
        let textColor = UIColor(editorTextColor)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: textColor]
        appearance.largeTitleTextAttributes = [.foregroundColor: textColor]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }
}

private struct CalendarScreen: View {
    let spaceURL: URL?
    @Binding var selectedDate: Date
    @Binding var selectedFileStatus: String
    @Binding var selectedFileURL: URL?
    @Binding var calendarHeight: CGFloat
    let onSelectDate: (Date) -> Void
    let diaryCountProvider: (Date) -> Int
    let onSelectToday: () -> Void
    let onSelectFolder: () -> Void
    @Binding var showSpacePicker: Bool
    let onPickFolder: (URL) -> Void
    private static let titleFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        List {
            Section("カレンダー") {
                CalendarView(
                    selectedDate: $selectedDate,
                    maxDate: Date(),
                    intrinsicHeight: $calendarHeight,
                    diaryCountProvider: diaryCountProvider
                ) { date in
                    onSelectDate(date)
                }
                .frame(height: calendarHeight > 0 ? calendarHeight : 360)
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
                if monthFiles.isEmpty {
                    Text("ファイルなし")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(monthFiles, id: \.self) { fileURL in
                    ShareLink(item: fileURL) {
                        HStack {
                            Text(fileURL.deletingPathExtension().lastPathComponent)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }
                }
            }
        }
        .navigationTitle(Self.titleFormatter.string(from: selectedDate))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("今日へ") {
                    onSelectToday()
                }
            }
        }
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

    private var monthFiles: [URL] {
        filesForVisibleMonth()
    }

    private func filesForVisibleMonth() -> [URL] {
        guard let spaceURL else {
            return []
        }
        let calendar = Calendar.current
        guard let monthInterval = calendar.dateInterval(of: .month, for: selectedDate) else {
            return []
        }
        var files: [URL] = []
        var current = monthInterval.start
        while current < monthInterval.end {
            files.append(contentsOf: DiaryFileManager.listDiaryFiles(for: current, in: spaceURL))
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else {
                break
            }
            current = next
        }
        return files.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}


#Preview {
    ContentView()
}
