//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var showSpacePicker = false
    @State private var showNavigator = false
    @State private var navigatorPath: [NavigatorDestination] = []
    @StateObject private var spaceManager = SpaceManager()
    @State private var selectedDate = Date()
    @State private var selectedFiles: [URL] = []
    @State private var selectedFileStatus: String = "Not created"
    private let calendarHeight: CGFloat = 320

    var body: some View {
        NavigationStack {
            Text("Editor")
                .navigationTitle("Editor")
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
            if spaceManager.spaceURL == nil {
                showSpacePicker = true
            } else {
                refreshFiles(for: selectedDate, createIfMissing: true)
            }
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            refreshFiles(for: selectedDate, createIfMissing: true)
        }
        .sheet(isPresented: $showNavigator) {
            NavigationStack(path: $navigatorPath) {
                SpaceListScreen(
                    spaceURL: spaceManager.spaceURL,
                    onSelectFolder: { showSpacePicker = true }
                )
                .navigationTitle("Space")
                .navigationDestination(for: NavigatorDestination.self) { destination in
                    switch destination {
                    case .calendar:
                        CalendarScreen(
                            selectedDate: $selectedDate,
                            selectedFiles: $selectedFiles,
                            selectedFileStatus: $selectedFileStatus,
                            calendarHeight: calendarHeight,
                            onSelectDate: handleDateSelection,
                            onCreate: createSelectedDateFile
                        )
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            showNavigator = false
                        }
                    }
                }
            }
            .onAppear {
                navigatorPath = [.calendar]
            }
        }
        .alert("Confirm", isPresented: Binding(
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
        .alert("Space selection", isPresented: Binding(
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
        .fileImporter(
            isPresented: $showSpacePicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let selectedURL = urls.first {
                spaceManager.handlePickedFolder(selectedURL)
            }
        }
    }

    private func refreshFiles(for date: Date, createIfMissing: Bool) {
        guard let spaceURL = spaceManager.spaceURL else {
            selectedFiles = []
            selectedFileStatus = "Space not selected"
            return
        }
        if createIfMissing {
            if let createdURL = DiaryFileManager.createNextDiaryFile(for: date, in: spaceURL) {
                selectedFileStatus = "Created: \(createdURL.lastPathComponent)"
            } else {
                selectedFileStatus = "Failed to create"
            }
        }
        selectedFiles = DiaryFileManager.listDiaryFiles(for: date, in: spaceURL)
        if selectedFiles.isEmpty {
            selectedFileStatus = "No files"
        }
    }

    private func createSelectedDateFile() {
        refreshFiles(for: selectedDate, createIfMissing: true)
    }

    private func handleDateSelection(_ date: Date) {
        selectedDate = date
        refreshFiles(for: date, createIfMissing: true)
    }
}

private enum NavigatorDestination: Hashable {
    case calendar
}

private struct SpaceListScreen: View {
    let spaceURL: URL?
    let onSelectFolder: () -> Void

    var body: some View {
        List {
            Section("Space") {
                if let spaceURL {
                    NavigationLink(value: NavigatorDestination.calendar) {
                        HStack {
                            Image(systemName: "folder")
                            Text(spaceURL.lastPathComponent)
                        }
                    }
                } else {
                    Button("Select Folder") {
                        onSelectFolder()
                    }
                }
            }
        }
    }
}

private struct CalendarScreen: View {
    @Binding var selectedDate: Date
    @Binding var selectedFiles: [URL]
    @Binding var selectedFileStatus: String
    let calendarHeight: CGFloat
    let onSelectDate: (Date) -> Void
    let onCreate: () -> Void

    var body: some View {
        List {
            Section("Calendar") {
                CalendarView(selectedDate: $selectedDate, maxDate: Date()) { date in
                    onSelectDate(date)
                }
                .frame(height: calendarHeight)
            }
            Section("Files") {
                HStack {
                    Text("Selected Date")
                    Spacer()
                    Button("Create") {
                        onCreate()
                    }
                }
                Text(selectedFileStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(selectedFiles, id: \.self) { fileURL in
                    Text(fileURL.lastPathComponent)
                }
            }
        }
        .navigationTitle("Calendar")
    }
}

#Preview {
    ContentView()
}
