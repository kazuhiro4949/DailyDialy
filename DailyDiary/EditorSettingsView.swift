//
//  EditorSettingsView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import SwiftUI

struct EditorSettingsView: View {
    @Binding var fontSize: Double
    @Binding var lineSpacing: Double
    @Binding var textColor: Color
    @Binding var backgroundColor: Color
    @Environment(\.dismiss) private var dismiss
    private let defaultFontSize: Double = 24
    private let defaultLineSpacing: Double = 4
    private let defaultTextColor: Color = .primary
    private let defaultBackgroundColor: Color = .clear

    var body: some View {
        NavigationStack {
            Form {
                Section("フォント") {
                    HStack {
                        Text("サイズ")
                        Spacer()
                        Text(String(format: "%.0f", fontSize))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $fontSize, in: 14...32, step: 1)
                    ColorPicker("色", selection: $textColor, supportsOpacity: false)
                }
                Section("背景") {
                    ColorPicker("背景色", selection: $backgroundColor, supportsOpacity: false)
                }
                Section("行間") {
                    HStack {
                        Text("行間")
                        Spacer()
                        Text(String(format: "%.0f", lineSpacing))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $lineSpacing, in: 0...12, step: 1)
                }
            }
            .navigationTitle("エディタ設定")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("デフォルト") {
                        fontSize = defaultFontSize
                        lineSpacing = defaultLineSpacing
                        textColor = defaultTextColor
                        backgroundColor = defaultBackgroundColor
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") {
                        dismiss()
                    }
                }
            }
        }
    }
}
