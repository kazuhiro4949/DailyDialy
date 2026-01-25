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
            refreshFiles(for: selectedDate, createIfMissing: true)
        }
        .onChange(of: spaceManager.spaceURL) { _, _ in
            refreshFiles(for: selectedDate, createIfMissing: true)
        }
        .sheet(isPresented: $showNavigator) {
            NavigationStack {
                CalendarScreen(
                    spaceURL: spaceManager.spaceURL,
                    selectedDate: $selectedDate,
                    selectedFiles: $selectedFiles,
                    selectedFileStatus: $selectedFileStatus,
                    calendarHeight: calendarHeight,
                    onSelectDate: handleDateSelection,
                    onCreate: createSelectedDateFile,
                    onSelectFolder: { showSpacePicker = true },
                    showSpacePicker: $showSpacePicker,
                    onPickFolder: { spaceManager.handlePickedFolder($0) }
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            showNavigator = false
                        }
                    }
                }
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

private struct CalendarScreen: View {
    let spaceURL: URL?
    @Binding var selectedDate: Date
    @Binding var selectedFiles: [URL]
    @Binding var selectedFileStatus: String
    let calendarHeight: CGFloat
    let onSelectDate: (Date) -> Void
    let onCreate: () -> Void
    let onSelectFolder: () -> Void
    @Binding var showSpacePicker: Bool
    let onPickFolder: (URL) -> Void

    var body: some View {
        List {
            Section("Calendar") {
                CalendarView(selectedDate: $selectedDate, maxDate: Date()) { date in
                    onSelectDate(date)
                }
                .frame(height: calendarHeight)
            }
            Section("Space") {
                Button {
                    onSelectFolder()
                } label: {
                    HStack {
                        Image(systemName: "folder")
                        Text(spaceURL?.deletingLastPathComponent().lastPathComponent ?? "Space not selected")
                    }
                }
            }
            Section("Files") {
                HStack {
                    Text("Selected Date")
                    Spacer()
                    Button("Create") {
                        onCreate()
                    }
                    .disabled(spaceURL == nil)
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
