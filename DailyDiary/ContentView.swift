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
    @State private var showCalendarPanel = false
    @State private var screenSize: CGSize = .zero
    @State private var isPartiallyFolded = false
    @State private var hasVerticalToolbar = false
    @State private var isKeyboardShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showEditorSettings = false
    @StateObject private var spaceManager = SpaceManager()
    @StateObject private var diaryState: DiaryState
    @AppStorage(EditorSettingsKeys.fontSize) private var editorFontSize: Double = 20
    @AppStorage(EditorSettingsKeys.lineSpacing) private var editorLineSpacing: Double = 4
    @AppStorage(EditorSettingsKeys.fontName) private var editorFontName: String = "Hiragino Sans"
    @AppStorage(EditorSettingsKeys.textColor) private var storedTextColor: String = ""
    @AppStorage(EditorSettingsKeys.backgroundColor) private var storedBackgroundColor: String = ""
    @AppStorage(EditorSettingsKeys.horizontalPadding) private var editorHorizontalPadding: Double = 0
    @AppStorage(EditorSettingsKeys.useSystemColors) private var useSystemEditorColors: Bool = false
    @AppStorage(EditorInputSoundKeys.mode) private var editorInputSoundMode: String = KeyInputSoundMode.custom.rawValue
    @AppStorage(EditorInputSoundKeys.customSound) private var editorCustomInputSound: String = CustomKeyInputSound.typewriterSoft.rawValue
    @AppStorage(HealthKitSettingsKeys.stepCount) private var healthStepCount = true
    @AppStorage(HealthKitSettingsKeys.walkingDistance) private var healthWalkingDistance = true
    @AppStorage(HealthKitSettingsKeys.heartRate) private var healthHeartRate = true
    @AppStorage(HealthKitSettingsKeys.sleepAnalysis) private var healthSleepAnalysis = true
    @AppStorage(HealthKitSettingsKeys.bodyMass) private var healthBodyMass = false
    @AppStorage(HealthKitSettingsKeys.height) private var healthHeight = false
    @AppStorage(HealthKitSettingsKeys.workouts) private var healthWorkouts = true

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
        return Color.fromRGBAString(storedBackgroundColor) ?? Color(.systemBackground)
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
                applyEditorObservers(mainScreen)
            )
        )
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
                    inputSoundMode: $editorInputSoundMode,
                    customInputSound: $editorCustomInputSound
                )
            }
            .sheet(isPresented: $showNavigator) {
                calendarNavigator(onDone: { showNavigator = false })
            }
    }

    private func applyEditorObservers<Content: View>(_ content: Content) -> some View {
        content
            .onAppear {
                diaryState.moveToTodayIfDateChanged(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
                presentSpacePickerIfNeeded()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    diaryState.moveToTodayIfDateChanged(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                }
            }
            .onChange(of: spaceManager.spaceURL) { _, _ in
                diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
                presentSpacePickerIfNeeded()
            }
            .onChange(of: diaryState.selectedFileURL) { _, _ in
                diaryState.loadSelectedFile(accessURL: spaceManager.scopeURL)
            }
            .onChange(of: diaryState.editorText) { _, _ in
                diaryState.handleEditorTextChange(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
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

    private var canShowCalendarPanel: Bool {
        AdaptiveLayout.showsCalendarBesideEditor(in: screenSize)
    }

    /// 編集中の入力欄が作り直されないよう、editorScreenは常に同じ位置に置く。
    private var mainScreen: some View {
        HStack(spacing: 0) {
            // フォルダ選択中に閉じられても、選び終わるまではパネルを残す。
            if showCalendarPanel && (canShowCalendarPanel || showSpacePicker) {
                HStack(spacing: 0) {
                    calendarNavigator(onDone: { setCalendarPanel(false) })
                        .frame(width: AdaptiveLayout.calendarPanelWidth(in: screenSize, isPartiallyFolded: isPartiallyFolded))
                    Divider()
                        .ignoresSafeArea()
                }
                .transition(.move(edge: .leading))
                .zIndex(1)
            }
            editorScreen
        }
        .background {
            Color.clear
                .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
                .ignoresSafeArea()
        }
        .background {
            Color.clear
                .onGeometryChange(for: Bool.self) {
                    AdaptiveLayout.isKeyboardShown(bottomInset: $0.safeAreaInsets.bottom)
                } action: { isKeyboardShown = $0 }
        }
        .onVerticalToolbarChange { hasVerticalToolbar = $0 }
        .onPartialFoldChange { isPartiallyFolded = $0 }
        .onChange(of: canShowCalendarPanel) { _, canShow in
            // シートを開いたまま画面が広がったら、横並びに切り替える。
            if canShow && showNavigator && !showSpacePicker {
                showNavigator = false
                showCalendarPanel = true
            }
        }
    }

    /// 手動の開閉だけをスライドさせる。折りたたみに伴う切り替えはシステムの動きに任せる。
    private func setCalendarPanel(_ isShown: Bool) {
        withAnimation(reduceMotion ? nil : .default) {
            showCalendarPanel = isShown
        }
    }

    private func toggleCalendar() {
        if canShowCalendarPanel {
            setCalendarPanel(!showCalendarPanel)
        } else {
            showNavigator = true
        }
    }

    /// iPhone Duoの縦バーは、キーボードが出ると入り切らない項目を自動の「…」に移す。
    /// iOS 27.3では、キーボード表示中にその「…」をタップしてもメニューが開かないため、
    /// 自動の「…」が出ないよう、先に標準のMenu 1つへまとめる。
    /// 自動の「…」がキーボード表示中も開くようになったら、この切り替えは外せる。
    private var usesCompactToolbar: Bool {
        hasVerticalToolbar && isKeyboardShown
    }

    private var settingsButton: some View {
        Button("設定", systemImage: "slider.horizontal.3") {
            showEditorSettings = true
        }
    }

    private var calendarButton: some View {
        Button(showCalendarPanel && canShowCalendarPanel ? "カレンダーを閉じる" : "カレンダー", systemImage: "calendar") {
            diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            toggleCalendar()
        }
    }

    private var todayButton: some View {
        Button("今日") {
            diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
        }
    }

    private var previousDayButton: some View {
        Button("前日", systemImage: "chevron.left") {
            diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            diaryState.goToPreviousDay(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
        }
    }

    private var nextDayButton: some View {
        Button("翌日", systemImage: "chevron.right") {
            diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            diaryState.goToNextDay(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
        }
        .disabled(diaryState.selectedDate >= Calendar.current.startOfDay(for: Date()))
    }

    private var editorScreen: some View {
        NavigationStack {
            ZStack {
                editorBackgroundColor
                    .ignoresSafeArea()
                    .foregroundStyle(editorTextColor)
                EditorTextView(
                    text: $diaryState.editorText,
                    selectedDate: diaryState.selectedDate,
                    fontSize: editorFontSize,
                    lineSpacing: editorLineSpacing,
                    fontName: editorFontName,
                    textColor: editorTextColor,
                    extraHorizontalInset: editorHorizontalPadding,
                    isEditable: true,
                    inputSoundSettings: EditorInputSoundSettings(
                        mode: KeyInputSoundMode(rawValue: editorInputSoundMode) ?? .custom,
                        customSound: CustomKeyInputSound(rawValue: editorCustomInputSound) ?? .typewriterSoft
                    ),
                    healthKitSettings: HealthKitDataSettings(
                        stepCount: healthStepCount,
                        walkingDistance: healthWalkingDistance,
                        heartRate: healthHeartRate,
                        sleepAnalysis: healthSleepAnalysis,
                        bodyMass: healthBodyMass,
                        height: healthHeight,
                        workouts: healthWorkouts
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.vertical, 8)
            }
            .ignoresSafeArea(.container, edges: .vertical)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(editorTitle)
                        .foregroundStyle(editorTextColor)
                }
                if usesCompactToolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("日記の操作", systemImage: "ellipsis") {
                            calendarButton
                            previousDayButton
                            nextDayButton
                            Divider()
                            settingsButton
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        todayButton
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        settingsButton
                    }
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                    ToolbarItemGroup(placement: .primaryAction) {
                        calendarButton
                        todayButton
                    }
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                    ToolbarItemGroup(placement: .primaryAction) {
                        previousDayButton
                        nextDayButton
                    }
                }
            }
        }
        .toolbarBackground(editorBackgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(editorTextColor)
    }

    private func calendarNavigator(onDone: @escaping () -> Void) -> some View {
        NavigationStack {
            CalendarScreen(
                spaceURL: spaceManager.spaceURL,
                accessURL: spaceManager.scopeURL,
                selectedDate: $diaryState.selectedDate,
                selectedFileStatus: $diaryState.selectedFileStatus,
                selectedFileURL: $diaryState.selectedFileURL,
                onSelectDate: { date in
                    diaryState.handleDateSelection(date, spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
                },
                diaryCountProvider: diaryCountProvider,
                onSelectToday: { diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL) },
                onSelectFolder: { showSpacePicker = true },
                showSpacePicker: $showSpacePicker,
                onPickFolder: { spaceManager.handlePickedFolder($0) },
                onFilesDeleted: {
                    diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
                },
                onDone: onDone
            )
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
    let onSelectDate: (Date) -> Void
    let diaryCountProvider: (Date) -> Int
    let onSelectToday: () -> Void
    let onSelectFolder: () -> Void
    @Binding var showSpacePicker: Bool
    let onPickFolder: (URL) -> Void
    let onFilesDeleted: () -> Void
    let onDone: () -> Void
    @State private var editMode: EditMode = .inactive
    @State private var selectedFileSelection: Set<URL> = []
    @State private var refreshToken = UUID()
    @State private var showDeleteConfirmation = false
    @State private var monthFiles: [URL] = []

    /// 一覧と印を読み直す条件。横並びでは入力のたびに再描画されるため、毎回フォルダを調べないようにする。
    private var contentKey: CalendarContentKey {
        CalendarContentKey(spaceURL: spaceURL, date: selectedDate, fileURL: selectedFileURL, refreshToken: refreshToken)
    }

    private var isEditing: Bool {
        editMode.isEditing
    }

    var body: some View {
        List(selection: $selectedFileSelection) {
            CalendarSectionView(
                selectedDate: $selectedDate,
                diaryCountProvider: diaryCountProvider,
                isEnabled: !isEditing,
                refreshToken: refreshToken,
                contentKey: contentKey,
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
        .onChange(of: contentKey, initial: true) { _, _ in
            monthFiles = filesForVisibleMonth()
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
        // 開いている日記を削除したとき、古い本文が書き戻されないようにする。
        onFilesDeleted()
    }
}

struct CalendarContentKey: Equatable {
    let spaceURL: URL?
    let date: Date
    let fileURL: URL?
    let refreshToken: UUID
}

private struct CalendarSectionView: View {
    @Binding var selectedDate: Date
    let diaryCountProvider: (Date) -> Int
    let isEnabled: Bool
    let refreshToken: UUID
    let contentKey: CalendarContentKey
    let onSelectDate: (Date) -> Void

    var body: some View {
        Section("カレンダー") {
            CalendarView(
                selectedDate: $selectedDate,
                maxDate: Date(),
                isEnabled: isEnabled,
                contentKey: contentKey,
                diaryCountProvider: diaryCountProvider
            ) { date in
                onSelectDate(date)
            }
            .disabled(!isEnabled)
            .id(refreshToken)
            .frame(maxWidth: AdaptiveLayout.calendarWidth)
            .clipped()
            .frame(maxWidth: .infinity)
            .listRowInsets(EdgeInsets())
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
