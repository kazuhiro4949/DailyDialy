//
//  ContentView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI

struct ContentView: View {
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            Text("Sidebar")
                .toolbar(removing: .sidebarToggle)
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
