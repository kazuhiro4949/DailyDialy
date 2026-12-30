//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import Combine
import SwiftUI
import UIKit
#if targetEnvironment(macCatalyst)
import AppKit
#endif

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSpacePicker = false
    @State private var pickedFolderURL: URL?
    /// カレンダーを開いているか。サイドバーとシートで共有し、回転や折りたたみをまたいで引き継ぐ。
    @State private var isCalendarOpen = false
    /// 編集中に画面が狭くなったため、シートを出さずに待っているか。
    @State private var isSheetDeferred = false
    /// カレンダーをサイドバーに出すか。大きさが分かるまではnil。
    @State private var usesSidebar: Bool?
    /// 列が1つにまとめられているか。折りたたみの途中でツールバーを変えると入力が途切れるため、終わってから更新する。
    @State private var isSingleColumn = false
    @State private var screenSize: CGSize?
    /// 回転や折りたたみの途中か。画面の更新を待たずに読めるよう、参照で持つ。
    @State private var screenTransition = ScreenTransition()
    @State private var isEditingText = false
    @State private var hasVerticalToolbar = false
    @State private var isKeyboardShown = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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
            .sheet(isPresented: calendarSheetBinding) {
                NavigationStack {
                    calendarNavigator(onDone: { setCalendar(false) })
                }
                .fullScreenCover(isPresented: spacePickerBinding(inSidebar: false), onDismiss: finishPickingFolder) {
                    spacePicker
                }
            }
            .fullScreenCover(isPresented: spacePickerBinding(inSidebar: true), onDismiss: finishPickingFolder) {
                spacePicker
            }
    }

    private var spacePicker: some View {
        DocumentPickerView(
            initialDirectory: spaceManager.spaceURL?.deletingLastPathComponent()
        ) { pickedURL in
            pickedFolderURL = pickedURL
            if showSpacePicker {
                showSpacePicker = false
            } else {
                // Macでは画面が閉じた後に選択結果が届き、onDismissでは受け取れない。
                finishPickingFolder()
            }
        }
    }

    /// シートの表示中は、その上からしかフォルダ選択を出せないため、表示元を分ける。
    private func spacePickerBinding(inSidebar: Bool) -> Binding<Bool> {
        Binding(
            get: { showSpacePicker && usesSidebar == inSidebar },
            set: { showSpacePicker = $0 }
        )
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

    /// 編集中の入力欄が作り直されないよう、表示方式によらず同じNavigationSplitViewに置く。
    /// 横長の広い画面ではサイドバーを使い、それ以外では日記だけを出してカレンダーはシートにする。
    private var mainScreen: some View {
        NavigationSplitView(
            columnVisibility: columnVisibilityBinding,
            preferredCompactColumn: .constant(.detail)
        ) {
            calendarNavigator(onDone: { setCalendar(false) })
                .toolbar(removing: removedSidebarToggle)
        } detail: {
            editorScreen
                .toolbar(removing: removedSidebarToggle)
                .navigationBarBackButtonHidden(usesSidebar != true)
                .background(SidebarSetting(isEnabled: usesSidebar == true))
        }
        .background {
            WindowSizeObserver(transition: screenTransition) { size in
                screenSize = size
                updateCalendarPlacement(for: size)
            }
            .ignoresSafeArea()
        }
        .background {
            Color.clear
                .onGeometryChange(for: Bool.self) {
                    AdaptiveLayout.isKeyboardShown(bottomInset: $0.safeAreaInsets.bottom)
                } action: { isKeyboardShown = $0 }
        }
        .onVerticalToolbarChange { hasVerticalToolbar = $0 }
        .onChange(of: horizontalSizeClass) { _, _ in
            updateCalendarPlacement(for: screenSize)
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { _ in
            isEditingText = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidEndEditingNotification)) { _ in
            isEditingText = false
        }
    }

    /// 実際の画面の大きさから、サイドバーとシートを切り替える。
    private func updateCalendarPlacement(for size: CGSize?) {
        // フォルダ選択中に表示元が消えないよう、選び終わるまで切り替えない。
        guard let size, usesSidebar == nil || !showSpacePicker else {
            return
        }
        // 回転中に列とシートを切り替えると反映されないことがあるため、終わってから確定した大きさで切り替える。
        guard !screenTransition.isActive else {
            return
        }
        isSingleColumn = horizontalSizeClass == .compact
        // 1列にまとめられる幅ではサイドバーを並べられないので、シートを使う。
        let fitsSidebar = AdaptiveLayout.showsCalendarBesideEditor(in: size) && !isSingleColumn
        guard fitsSidebar != usesSidebar else {
            return
        }
        // 入力の途中でシートが本文を覆わないようにする。開いていたことは覚えておき、広げたら戻す。
        isSheetDeferred = !fitsSidebar && isCalendarOpen && isEditingText
        usesSidebar = fitsSidebar
    }

    private var columnVisibilityBinding: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { usesSidebar == true && isCalendarOpen ? .all : .detailOnly },
            set: { visibility in
                // 狭い画面への切り替えでシステムが列を隠しても、開いていたことは残す。
                guard usesSidebar == true, horizontalSizeClass != .compact, !screenTransition.isActive else {
                    return
                }
                isCalendarOpen = visibility != .detailOnly
            }
        )
    }

    private var calendarSheetBinding: Binding<Bool> {
        Binding(
            // 設定を開いたまま狭くなったときは、設定を閉じてから出す。
            get: { usesSidebar == false && isCalendarOpen && !isSheetDeferred && !showEditorSettings },
            set: { isPresented in
                // サイドバーへの切り替えで閉じるときは、開いた状態を引き継ぐ。
                if !isPresented && usesSidebar == false {
                    isCalendarOpen = false
                }
            }
        )
    }

    private var isCalendarVisible: Bool {
        isCalendarOpen && !isSheetDeferred
    }

    private func setCalendar(_ isShown: Bool) {
        withAnimation {
            isSheetDeferred = false
            isCalendarOpen = isShown
        }
    }

    /// シートを使う画面と、カレンダーの項目があるMenuを出している間は、標準のサイドバーボタンを出さない。
    /// 1列の画面にはもともと出ない。そこで取り除いておくと、広げたときに戻らないため、何も指定しない。
    private var removedSidebarToggle: ToolbarDefaultItemKind? {
        guard let usesSidebar, !isSingleColumn else {
            return nil
        }
        return usesSidebar && !usesCompactToolbar ? nil : .sidebarToggle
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
        Button(isCalendarVisible ? "カレンダーを閉じる" : "カレンダー", systemImage: "calendar") {
            diaryState.persistCurrentEntryIfNeeded(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            setCalendar(!isCalendarVisible)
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
                    // サイドバーを使う画面では、標準のサイドバーボタンと重複するため出さない。
                    if usesSidebar != true {
                        calendarButton
                    }
                    todayButton
                }
                ToolbarSpacer(.flexible, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    previousDayButton
                    nextDayButton
                }
            }
        }
        // 1列の画面ではカレンダー側の.inlineを引き継ぎ、本文の上の余白が詰まるため、明示する。
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(editorBackgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(editorTextColor)
    }

    private func calendarNavigator(onDone: @escaping () -> Void) -> some View {
        CalendarScreen(
            spaceURL: spaceManager.spaceURL,
            accessURL: spaceManager.scopeURL,
            selectedDate: $diaryState.selectedDate,
            selectedFileStatus: $diaryState.selectedFileStatus,
            selectedFileURL: $diaryState.selectedFileURL,
            openText: openDiaryText,
            isInSidebar: usesSidebar == true,
            onSelectDate: { date in
                diaryState.handleDateSelection(date, spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL)
            },
            diaryCountProvider: diaryCountProvider,
            onSelectToday: { diaryState.selectToday(spaceURL: spaceManager.spaceURL, accessURL: spaceManager.scopeURL) },
            onSelectFolder: { showSpacePicker = true },
            onFilesDeleted: {
                diaryState.refreshFiles(in: spaceManager.spaceURL, accessURL: spaceManager.scopeURL, createIfMissing: false)
            },
            onDone: onDone
        )
    }

    /// 編集画面に読み込み済みの本文。日付を変えた直後の、前の日の本文が残っている間はnil。
    private var openDiaryText: String? {
        guard let fileURL = diaryState.selectedFileURL, diaryState.editorStatus == fileURL.lastPathComponent else {
            return nil
        }
        return diaryState.editorText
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
        setCalendar(true)
        showSpacePicker = true
    }

    private func finishPickingFolder() {
        // 選択中に回転や折りたたみがあれば、ここで反映する。
        updateCalendarPlacement(for: screenSize)
        guard let pickedFolderURL else {
            return
        }
        self.pickedFolderURL = nil
        spaceManager.handlePickedFolder(pickedFolderURL)
    }
}

@MainActor
private final class ScreenTransition {
    var isActive = false
}

/// ウインドウの実際の大きさを通知する。回転や折りたたみの間は待ち、終わった時点の大きさを必ず通知する。
private struct WindowSizeObserver: UIViewControllerRepresentable {
    let transition: ScreenTransition
    let onChange: (CGSize) -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller(transition: transition, onChange: onChange)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onChange = onChange
    }

    final class Controller: UIViewController {
        var onChange: (CGSize) -> Void
        private let transition: ScreenTransition
        private var transitionCount = 0
        private var reportedSize: CGSize?

        init(transition: ScreenTransition, onChange: @escaping (CGSize) -> Void) {
            self.transition = transition
            self.onChange = onChange
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            scheduleReport()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            scheduleReport()
        }

        override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
            super.viewWillTransition(to: size, with: coordinator)
            transitionCount += 1
            transition.isActive = true
            let isQueued = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.finishTransition()
            }
            if !isQueued {
                DispatchQueue.main.async { [weak self] in
                    self?.finishTransition()
                }
            }
        }

        private func finishTransition() {
            transitionCount -= 1
            guard transitionCount == 0 else {
                return
            }
            transition.isActive = false
            // 大きさが同じでも、回転中に見送った切り替えを反映できるよう通知し直す。
            reportedSize = nil
            scheduleReport()
        }

        /// SwiftUIの更新中に状態を変えないよう、次の周回で通知する。
        private func scheduleReport() {
            DispatchQueue.main.async { [weak self] in
                self?.report()
            }
        }

        private func report() {
            guard !transition.isActive, let size = view.window?.bounds.size, size != reportedSize else {
                return
            }
            reportedSize = size
            onChange(size)
        }
    }
}

/// シートを使う画面で、サイドバーが出ないようにする。SwiftUIの設定だけでは防げない。
private struct SidebarSetting: UIViewControllerRepresentable {
    let isEnabled: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isEnabled = isEnabled
        controller.apply()
    }

    final class Controller: UIViewController {
        var isEnabled = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            apply()
        }

        /// サイドバーが出ると日記の幅が変わるので、ここで気づける。
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            hideSidebarIfNeeded()
        }

        func apply() {
            // 画面端のスワイプで出ないようにする。
            if let splitViewController, splitViewController.presentsWithGesture != isEnabled {
                splitViewController.presentsWithGesture = isEnabled
            }
            hideSidebarIfNeeded()
        }

        /// iOS 27.3では、縦長に回すとシステムがサイドバーを隠した直後に、
        /// columnVisibilityが.detailOnlyでもSwiftUIが出し直し、シートの後ろに残る。
        private func hideSidebarIfNeeded() {
            // レイアウトの途中で列を変えないよう、次の周回で隠す。
            DispatchQueue.main.async { [weak self] in
                guard let self, !isEnabled, let splitViewController,
                      !splitViewController.isCollapsed, splitViewController.displayMode != .secondaryOnly
                else {
                    return
                }
                splitViewController.hide(.primary)
            }
        }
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

func preferredDateLocale() -> Locale {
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
    let openText: String?
    let isInSidebar: Bool
    let onSelectDate: (Date) -> Void
    let diaryCountProvider: (Date) -> Int
    let onSelectToday: () -> Void
    let onSelectFolder: () -> Void
    let onFilesDeleted: () -> Void
    let onDone: () -> Void
    @AppStorage(CalendarDisplayMode.storageKey) private var displayMode = CalendarDisplayMode.calendar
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
        VStack(spacing: 0) {
            Picker("表示", selection: $displayMode) {
                Text("カレンダー").tag(CalendarDisplayMode.calendar)
                Text("リスト").tag(CalendarDisplayMode.list)
            }
            .pickerStyle(.segmented)
            .disabled(isEditing)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            switch displayMode {
            case .calendar:
                calendarList
            case .list:
                DiaryListView(
                    spaceURL: spaceURL,
                    accessURL: accessURL,
                    contentKey: contentKey,
                    openText: openText,
                    onSelect: openEntry
                )
            }
        }
        .background(isInSidebar ? Color.clear : Color(.systemGroupedBackground))
        .environment(\.editMode, $editMode)
        .navigationTitle(displayMode == .list ? "日記" : localizedLongDate(selectedDate))
        .navigationBarTitleDisplayMode(.inline)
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
                // 編集で選ぶファイルの一覧は、カレンダー側にだけある。
                if displayMode == .calendar {
                    Button(isEditing ? "完了" : "編集") {
                        editMode = isEditing ? .inactive : .active
                        if !isEditing {
                            selectedFileSelection.removeAll()
                        }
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
    }

    /// リストから日記を開く。シートでは日記が隠れているので閉じ、サイドバーでは並べたままにする。
    private func openEntry(_ date: Date) {
        onSelectDate(date)
        if !isInSidebar {
            onDone()
        }
    }

    private var calendarList: some View {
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
