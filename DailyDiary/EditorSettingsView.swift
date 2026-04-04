//
//  EditorSettingsView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import SwiftUI
import UIKit

struct EditorSettingsView: View {
    @Binding var fontSize: Double
    @Binding var lineSpacing: Double
    @Binding var fontName: String
    @Binding var textColor: Color
    @Binding var backgroundColor: Color
    @Binding var horizontalPadding: Double
    @Binding var useSystemColors: Bool
    @Binding var inputSoundMode: String
    @Binding var customInputSound: String
    @AppStorage(HealthKitSettingsKeys.stepCount) private var healthStepCount = true
    @AppStorage(HealthKitSettingsKeys.walkingDistance) private var healthWalkingDistance = true
    @AppStorage(HealthKitSettingsKeys.heartRate) private var healthHeartRate = true
    @AppStorage(HealthKitSettingsKeys.sleepAnalysis) private var healthSleepAnalysis = true
    @AppStorage(HealthKitSettingsKeys.bodyMass) private var healthBodyMass = false
    @AppStorage(HealthKitSettingsKeys.height) private var healthHeight = false
    @AppStorage(HealthKitSettingsKeys.workouts) private var healthWorkouts = true
    @Environment(\.dismiss) private var dismiss
    private let defaultFontSize: Double = 24
    private let defaultLineSpacing: Double = 4
    private let defaultFontName: String = "Hiragino Sans"
    private let defaultTextColor: Color = .primary
    private let defaultBackgroundColor: Color = Color(.systemBackground)
    private var defaultHorizontalPadding: Double {
        UIDevice.current.userInterfaceIdiom == .pad ? 80 : 0
    }
    private let presets: [ColorPreset] = {
        let palettes: [ColorPalette] = [
            ColorPalette(
                name: "Palette A",
                colors: [
                    PaletteColor(name: "#fffceb", hex: "#fffceb"),
                    PaletteColor(name: "#faf5cd", hex: "#faf5cd"),
                    PaletteColor(name: "#38332f", hex: "#38332f"),
                    PaletteColor(name: "#d1d7cd", hex: "#d1d7cd")
                ]
            ),
            ColorPalette(
                name: "Palette B",
                colors: [
                    PaletteColor(name: "#001731", hex: "#001731"),
                    PaletteColor(name: "#f0eae6", hex: "#f0eae6"),
                    PaletteColor(name: "#b0a69d", hex: "#b0a69d"),
                    PaletteColor(name: "#3177ce", hex: "#3177ce")
                ]
            ),
            ColorPalette(
                name: "Palette C",
                colors: [
                    PaletteColor(name: "#391E10", hex: "#391E10"),
                    PaletteColor(name: "#734128", hex: "#734128"),
                    PaletteColor(name: "#FDFCE8", hex: "#FDFCE8")
                ]
            )
        ]
        var items: [ColorPreset] = []
        for palette in palettes {
            let darkest = palette.darkestHex
            let lightest = palette.lightestHex
            for color in palette.colors {
                let textHex = color.luminance < 0.5 ? lightest : darkest
                items.append(
                    ColorPreset(
                        name: "\(palette.name) \(color.name)",
                        text: Color(hex: textHex),
                        background: Color(hex: color.hex),
                        displayText: Color(hex: textHex),
                        isSystem: false
                    )
                )
            }
        }
        items.append(ColorPreset(name: "White / Black", text: .white, background: .black, displayText: .white, isSystem: false))
        items.append(ColorPreset(name: "System", text: .primary, background: Color(.systemBackground), displayText: .primary, isSystem: true))
        return items
    }()

    var body: some View {
        NavigationStack {
            Form {
                Section("プリセット") {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 56), spacing: 12)],
                        spacing: 12
                    ) {
                        ForEach(presets) { preset in
                            Button {
                                useSystemColors = preset.isSystem
                                textColor = preset.text
                                backgroundColor = preset.background
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(preset.background)
                                        .frame(width: 48, height: 48)
                                    Text("A")
                                        .font(.headline)
                                        .foregroundStyle(preset.displayText)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(preset.name)
                        }
                    }
                }
                Section("フォント") {
                    Picker("フォント", selection: $fontName) {
                        ForEach(EditorFont.allCases) { font in
                            Text(font.displayName).tag(font.name)
                        }
                    }
                    HStack {
                        Text("サイズ")
                        Spacer()
                        Text(String(format: "%.0f", fontSize))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $fontSize, in: 14...32, step: 1)
                    ColorPicker("色", selection: $textColor, supportsOpacity: false)
                        .onChange(of: textColor) { _, _ in
                            useSystemColors = false
                        }
                }
                Section("背景") {
                    ColorPicker("背景色", selection: $backgroundColor, supportsOpacity: false)
                        .onChange(of: backgroundColor) { _, _ in
                            useSystemColors = false
                        }
                }
                Section("横幅") {
                    HStack {
                        Text("内側余白")
                        Spacer()
                        Text(String(format: "%.0f", horizontalPadding))
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: $horizontalPadding,
                        in: 0...200,
                        step: 2
                    )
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
                Section("キー入力音") {
                    Picker("音", selection: $inputSoundMode) {
                        ForEach(KeyInputSoundMode.allCases) { mode in
                            Text(mode.displayName).tag(mode.rawValue)
                        }
                    }

                    if inputSoundMode != KeyInputSoundMode.off.rawValue {
                        Picker("カスタム音", selection: $customInputSound) {
                            ForEach(CustomKeyInputSound.allCases) { sound in
                                Text(sound.displayName).tag(sound.rawValue)
                            }
                        }
                    }
                }
                Section("ヘルスケアデータ") {
                    Toggle("歩数", isOn: $healthStepCount)
                    Toggle("歩行距離", isOn: $healthWalkingDistance)
                    Toggle("心拍数", isOn: $healthHeartRate)
                    Toggle("睡眠", isOn: $healthSleepAnalysis)
                    Toggle("体重", isOn: $healthBodyMass)
                    Toggle("身長", isOn: $healthHeight)
                    Toggle("ワークアウト", isOn: $healthWorkouts)
                }
            }
            .navigationTitle("エディタ設定")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("デフォルト") {
                        fontSize = defaultFontSize
                        lineSpacing = defaultLineSpacing
                        fontName = defaultFontName
                        textColor = defaultTextColor
                        backgroundColor = defaultBackgroundColor
                        horizontalPadding = defaultHorizontalPadding
                        useSystemColors = false
                        inputSoundMode = KeyInputSoundMode.custom.rawValue
                        customInputSound = CustomKeyInputSound.typewriterSoft.rawValue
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

private enum EditorFont: String, CaseIterable, Identifiable {
    case hiraginoGothic = "Hiragino Sans"
    case hiraginoMincho = "Hiragino Mincho ProN"
    case ibmPlexSansJP = "IBMPlexSansJP-Regular"
    case notoSerifJP = "NotoSerifJP-Regular"
    case kleeOne = "KleeOne-Regular"

    var id: String { rawValue }
    var name: String { rawValue }

    var displayName: String {
        switch self {
        case .hiraginoGothic:
            return "ヒラギノゴシック"
        case .hiraginoMincho:
            return "ヒラギノ明朝"
        case .ibmPlexSansJP:
            return "IBM Plex Sans JP"
        case .notoSerifJP:
            return "Noto Serif JP"
        case .kleeOne:
            return "KleeOne"
        }
    }
}

private struct ColorPreset: Identifiable {
    let id = UUID()
    let name: String
    let text: Color
    let background: Color
    let displayText: Color
    let isSystem: Bool
}

private struct PaletteColor {
    let name: String
    let hex: String
    var luminance: Double {
        Color.hexLuminance(hex)
    }
}

private struct ColorPalette {
    let name: String
    let colors: [PaletteColor]

    var darkestHex: String {
        colors.min(by: { $0.luminance < $1.luminance })?.hex ?? "#000000"
    }

    var lightestHex: String {
        colors.max(by: { $0.luminance < $1.luminance })?.hex ?? "#FFFFFF"
    }
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    static func hexLuminance(_ hex: String) -> Double {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
    }
}
