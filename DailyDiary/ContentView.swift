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
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSpacePicker = false
    @State private var showNavigator = false
    @State private var showEditorSettings = false
    @StateObject private var spaceManager = SpaceManager()
    @StateObject private var diaryState: DiaryState
    @State private var calendarHeight: CGFloat = 0
    @AppStorage(EditorSettingsKeys.fontSize) private var editorFontSize: Double = 20
    @AppStorage(EditorSettingsKeys.lineSpacing) private var editorLineSpacing: Double = 4
    @AppStorage(EditorSettingsKeys.fontName) private var editorFontName: String = "Hiragino Sans"
    @AppStorage(EditorSettingsKeys.textColor) private var storedTextColor: String = ""
    @AppStorage(EditorSettingsKeys.backgroundColor) private var storedBackgroundColor: String = ""
    @AppStorage(EditorSettingsKeys.horizontalPadding) private var editorHorizontalPadding: Double = 80
    @AppStorage(EditorSettingsKeys.useSystemColors) private var useSystemEditorColors: Bool = false
    @State private var navigationRefreshToken = UUID()

    private var editorTitle: String {
        localizedLongDate(diaryState.selectedDate)
    }

    private var editorTextColor: Color {
        if useSystemEditorColors {
            return .primary
        }
        return Color.fromRGBAString(storedTextColor) ?? .primary
    }

    private var editorBackgroundColor: Color {
        if useSystemEditorColors {
            return Color(.systemBackground)
        }
        return Color.fromRGBAString(storedBackgroundColor) ?? .clear
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: { editorTextColor },
            set: { newValue in
                storedTextColor = newValue.rgbaString
                useSystemEditorColors = false
            }
        )
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: { editorBackgroundColor },
            set: { newValue in
                storedBackgroundColor = newValue.rgbaString
                useSystemEditorColors = false
            }
        )
    }

    init() {
        _diaryState = StateObject(wrappedValue: DiaryState())
    }

    var body: some View {
        applyEditorAlerts(
            applyEditorSheets(
                applyEditorObservers(editorScreen)
            )
        )
        .onAppear {
            for family in UIFont.familyNames.sorted() {
                print(family)
                for name in UIFont.fontNames(forFamilyName: family) {
                    print("  \(name)")
                }
            }
        }
    }

    private func applyEditorSheets<Content: View>(_ content: Content) -> some View {
        content
            .sheet(isPresented: $showEditorSettings) {
                EditorSettingsView(
                    fontSize: $editorFontSize,
                    lineSpacing: $editorLineSpacing,
                fontName: $editorFontName,
                    textColor: textColorBinding,
                    backgroundColor: backgroundColorBinding,
                    horizontalPadding: $editorHorizontalPadding,
                    useSystemColors: $useSystemEditorColors,
                    onDismiss: {
                        applyNavigationTitleColor()
                    }
                )
            }
            .sheet(isPresented: $showNavigator) {
                calendarSheet
            }
    }

    private func applyEditorObservers<Content: View>(_ content: Content) -> some View {
        content
            .onAppear {
                moveToToday()
                diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
                applyNavigationTitleColor()
                presentSpacePickerIfNeeded()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    moveToToday()
                }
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
            .onChange(of: storedTextColor) { _, _ in
                applyNavigationTitleColor()
            }
            .onChange(of: storedBackgroundColor) { _, _ in
                applyNavigationTitleColor()
            }
            .onChange(of: useSystemEditorColors) { _, _ in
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
    }

    private func applyEditorAlerts<Content: View>(_ content: Content) -> some View {
        content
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
                        fontName: editorFontName,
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
        .id(navigationRefreshToken)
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
        DispatchQueue.main.async {
            navigationRefreshToken = UUID()
        }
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

    private func moveToToday() {
        diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
        applyNavigationTitleColor()
    }


    private func presentSpacePickerIfNeeded() {
        guard spaceManager.spaceURL == nil else {
            return
        }
        showNavigator = true
        showSpacePicker = true
    }
}

private enum EditorSettingsKeys {
    static let fontSize = "EditorSettings.fontSize"
    static let lineSpacing = "EditorSettings.lineSpacing"
    static let fontName = "EditorSettings.fontName"
    static let textColor = "EditorSettings.textColor"
    static let backgroundColor = "EditorSettings.backgroundColor"
    static let horizontalPadding = "EditorSettings.horizontalPadding"
    static let useSystemColors = "EditorSettings.useSystemColors"
}

private extension Color {
    var rgbaString: String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(r),\(g),\(b),\(a)"
    }

    static func fromRGBAString(_ value: String) -> Color? {
        let parts = value.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 4 else {
            return nil
        }
        return Color(red: parts[0], green: parts[1], blue: parts[2], opacity: parts[3])
    }
}

private func preferredDateLocale() -> Locale {
    let language = Locale.preferredLanguages.first ?? ""
    if language.hasPrefix("ja") {
        return Locale(identifier: "ja_JP")
    }
    return Locale.autoupdatingCurrent
}

private func localizedLongDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = preferredDateLocale()
    formatter.calendar = Calendar.autoupdatingCurrent
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter.string(from: date)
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
        .navigationTitle(localizedLongDate(selectedDate))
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
