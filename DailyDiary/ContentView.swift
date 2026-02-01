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
    @State private var editorFontSize: Double = 20
    @State private var editorLineSpacing: Double = 4
    @State private var editorTextColor: Color = .primary
    @State private var editorBackgroundColor: Color = .clear
    @State private var editorHorizontalPadding: Double = 80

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
                backgroundColor: $editorBackgroundColor,
                horizontalPadding: $editorHorizontalPadding,
                onDismiss: {
                    applyNavigationTitleColor()
                }
            )
        }
        .onAppear {
            diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
            applyNavigationTitleColor()
            presentSpacePickerIfNeeded()
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
            presentSpacePickerIfNeeded()
        }
        .onChange(of: editorTextColor) { _, _ in
            applyNavigationTitleColor()
        }
        .onChange(of: editorBackgroundColor) { _, _ in
            applyNavigationTitleColor()
        }
        .onChange(of: diaryState.selectedDate) { _, _ in
            applyNavigationTitleColor()
        }
        .onChange(of: diaryState.selectedDate) { _, _ in
            diaryState.persistSelectedDate()
        }
        .onChange(of: diaryState.selectedFileURL) { _, _ in
            diaryState.loadSelectedFile(accessURL: spaceManager.scopeURL)
        }
        .onChange(of: diaryState.editorText) { _, _ in
            diaryState.saveEditorText(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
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
                EditorTextView(
                    text: $diaryState.editorText,
                    fontSize: editorFontSize,
                    lineSpacing: editorLineSpacing,
                    textColor: editorTextColor,
                    extraHorizontalInset: editorHorizontalPadding,
                    isEditable: true
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.vertical, 8)
            }
            .ignoresSafeArea(.container, edges: .vertical)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showEditorSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
                ToolbarSpacer(.flexible, placement: .primaryAction)
                ToolbarItem(placement: .principal) {
                    Text(editorTitle)
                        .foregroundStyle(editorTextColor)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        showNavigator = true
                    } label: {
                        Image(systemName: "calendar")
                    }
                    Button("今日") {
                        diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                    }
                }
                ToolbarSpacer(.flexible, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.goToPreviousDay(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    Button {
                        diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.removeEmptySelectedFile(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                        diaryState.goToNextDay(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(Calendar.current.startOfDay(for: diaryState.selectedDate) >= Calendar.current.startOfDay(for: Date()))
                }
            }
        }
    }

    private var calendarSheet: some View {
        NavigationStack {
            CalendarScreen(
                spaceURL: spaceManager.spaceURL,
                accessURL: spaceManager.scopeURL,
                selectedDate: $diaryState.selectedDate,
                selectedFileStatus: $diaryState.selectedFileStatus,
                selectedFileURL: $diaryState.selectedFileURL,
                calendarHeight: $calendarHeight,
                onSelectDate: { date in
                    diaryState.handleDateSelection(date, spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                },
                diaryCountProvider: diaryCountProvider,
                onSelectToday: { diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL) },
                onSelectFolder: { showSpacePicker = true },
                showSpacePicker: $showSpacePicker,
                onPickFolder: { spaceManager.handlePickedFolder($0) },
                onDone: {
                    diaryState.createSelectedDateFile(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                    showNavigator = false
                }
            )
        }
        .onAppear {
            applyDefaultNavigationAppearance()
        }
        .onDisappear {
            applyNavigationTitleColor()
        }
    }

    private var diaryCountProvider: (Date) -> Int {
        { date in
            guard let spaceURL = spaceManager.spaceURL else {
                return 0
            }
            return DiaryFileManager.listDiaryFiles(for: date, in: spaceURL, accessURL: spaceManager.scopeURL).count
        }
    }


    private func applyNavigationTitleColor() {
        let textColor = UIColor(editorTextColor)
        let backgroundColor = UIColor(editorBackgroundColor)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = backgroundColor
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [.foregroundColor: textColor]
        appearance.largeTitleTextAttributes = [.foregroundColor: textColor]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }

    private func applyDefaultNavigationAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.titleTextAttributes = [.foregroundColor: UIColor.label]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.label]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }

    private func presentSpacePickerIfNeeded() {
        guard spaceManager.spaceURL == nil else {
            return
        }
        showNavigator = true
        showSpacePicker = true
    }
}

private struct CalendarScreen: View {
    let spaceURL: URL?
    let accessURL: URL?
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
    let onDone: () -> Void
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
    @State private var editMode: EditMode = .inactive
    @State private var selectedFileSelection: Set<URL> = []
    @State private var refreshToken = UUID()
    @State private var showDeleteConfirmation = false
    private var isEditing: Bool {
        editMode.isEditing
    }

    var body: some View {
        List(selection: $selectedFileSelection) {
            CalendarSectionView(
                selectedDate: $selectedDate,
                calendarHeight: $calendarHeight,
                diaryCountProvider: diaryCountProvider,
                isEnabled: !isEditing,
                refreshToken: refreshToken,
                onSelectDate: onSelectDate
            )
            SpaceSectionView(
                spaceURL: spaceURL,
                isEnabled: !isEditing,
                onSelectFolder: onSelectFolder
            )
            FileSectionView(
                monthFiles: monthFiles,
                isEditing: isEditing
            )
        }
        .environment(\.editMode, $editMode)
        .navigationTitle(Self.titleFormatter.string(from: selectedDate))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !isEditing {
                    Button {
                        onSelectToday()
                    } label: {
                        Image(systemName: "calendar.badge.clock")
                    }
                    .accessibilityLabel("今日へ")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(isEditing ? "完了" : "編集") {
                    editMode = isEditing ? .inactive : .active
                    if !isEditing {
                        selectedFileSelection.removeAll()
                    }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                if !isEditing {
                    Button("完了") {
                        onDone()
                    }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                if isEditing && !selectedFileSelection.isEmpty {
                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Label("削除", systemImage: "trash")
                    }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                if isEditing && !selectedFileSelection.isEmpty {
                    ShareLink(items: Array(selectedFileSelection)) {
                        Label("共有", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .alert("確認", isPresented: $showDeleteConfirmation) {
            Button("削除", role: .destructive) {
                deleteSelectedFiles()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("この操作は戻せません。本当に削除しますか？")
        }
        .onChange(of: spaceURL?.path) { _, _ in
            refreshToken = UUID()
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
        _ = refreshToken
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
            files.append(contentsOf: DiaryFileManager.listDiaryFiles(for: current, in: spaceURL, accessURL: accessURL))
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else {
                break
            }
            current = next
        }
        return files.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func deleteSelectedFiles() {
        guard !selectedFileSelection.isEmpty else {
            return
        }
        for fileURL in selectedFileSelection {
            let scopeURL = accessURL ?? fileURL
            let didStart = scopeURL.startAccessingSecurityScopedResource()
            defer { if didStart { scopeURL.stopAccessingSecurityScopedResource() } }
            try? FileManager.default.removeItem(at: fileURL)
        }
        selectedFileSelection.removeAll()
        refreshToken = UUID()
    }
}

private struct CalendarSectionView: View {
    @Binding var selectedDate: Date
    @Binding var calendarHeight: CGFloat
    let diaryCountProvider: (Date) -> Int
    let isEnabled: Bool
    let refreshToken: UUID
    let onSelectDate: (Date) -> Void

    var body: some View {
        Section("カレンダー") {
            CalendarView(
                selectedDate: $selectedDate,
                maxDate: Date(),
                isEnabled: isEnabled,
                refreshToken: refreshToken,
                intrinsicHeight: $calendarHeight,
                diaryCountProvider: diaryCountProvider
            ) { date in
                onSelectDate(date)
            }
            .frame(height: calendarHeight > 0 ? calendarHeight : 360)
            .disabled(!isEnabled)
            .id(refreshToken)
        }
    }
}

private struct SpaceSectionView: View {
    let spaceURL: URL?
    let isEnabled: Bool
    let onSelectFolder: () -> Void

    var body: some View {
        Section("スペース") {
            Button {
                onSelectFolder()
            } label: {
                HStack {
                    Image(systemName: "folder")
                    Text(spaceURL?.deletingLastPathComponent().lastPathComponent ?? "スペース未選択")
                }
            }
            .disabled(!isEnabled)
        }
    }
}

private struct FileSectionView: View {
    let monthFiles: [URL]
    let isEditing: Bool

    var body: some View {
        Section("ファイル") {
            if monthFiles.isEmpty {
                Text("ファイルなし")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(monthFiles, id: \.self) { fileURL in
                FileRowView(
                    fileURL: fileURL,
                    isEditing: isEditing
                )
                .tag(fileURL)
            }
        }
    }
}

private struct FileRowView: View {
    let fileURL: URL
    let isEditing: Bool

    var body: some View {
        Group {
            if isEditing {
                HStack {
                    fileNameView
                }
            } else {
                ShareLink(item: fileURL) {
                    HStack {
                        fileNameView
                    }
                }
            }
        }
    }

    private var fileNameView: some View {
        Text(fileURL.deletingPathExtension().lastPathComponent)
            .font(.caption)
            .lineLimit(1)
            .truncationMode(.head)
    }
}


#Preview {
    ContentView()
}
