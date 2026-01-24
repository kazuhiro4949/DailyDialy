//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State private var showSpacePicker = false
    @StateObject private var spaceManager = SpaceManager()

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Space")
                    .font(.headline)
                if let spaceURL = spaceManager.spaceURL {
                    Text(spaceURL.lastPathComponent)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Space not selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sidebar")
            .toolbar(removing: .sidebarToggle)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSpacePicker = true
                    } label: {
                        Image(systemName: "folder")
                    }
                }
            }
        } content: {
            Text("Calendar")
                .navigationTitle("Calendar")
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            toggleSidebar()
                        } label: {
                            Image(systemName: "sidebar.left")
                        }
                    }
                }
        } detail: {
            Text("Editor")
                .navigationTitle("Editor")
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            toggleCalendar()
                        } label: {
                            Image(systemName: "calendar")
                        }
                    }
                }
        }
        .onAppear {
            columnVisibility = .detailOnly
            if spaceManager.spaceURL == nil {
                showSpacePicker = true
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

    private func toggleCalendar() {
        columnVisibility = (columnVisibility == .detailOnly) ? .all : .detailOnly
    }

    private func toggleSidebar() {
        columnVisibility = (columnVisibility == .all) ? .doubleColumn : .all
    }
}

#Preview {
    ContentView()
}
