//
//  EditorInputSoundSettings.swift
//  DailyDiary
//

import AudioToolbox

enum KeyInputSoundMode: String, CaseIterable, Identifiable {
    case off
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off:
            return "オフ"
        case .custom:
            return "カスタム"
        }
    }
}

enum CustomKeyInputSound: String, CaseIterable, Identifiable {
    case typewriterSoft
    case typewriterBackspace
    case sharpClick

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .typewriterSoft:
            return "Typewriter Soft"
        case .typewriterBackspace:
            return "Typewriter Backspace"
        case .sharpClick:
            return "Sharp Click"
        }
    }

    var resourceName: String {
        switch self {
        case .typewriterSoft:
            return "mixkit-typewriter-soft-click-1125"
        case .typewriterBackspace:
            return "typewriter-backspace-1"
        case .sharpClick:
            return "click-sharp"
        }
    }

    var resourceExtension: String {
        "wav"
    }
}

struct EditorInputSoundSettings {
    var mode: KeyInputSoundMode
    var customSound: CustomKeyInputSound
}

enum EditorInputSoundKeys {
    static let mode = "EditorInputSound.mode"
    static let customSound = "EditorInputSound.customSound"
}

final class InputClickSoundManager {
    static let shared = InputClickSoundManager()

    private var systemSoundIDs: [CustomKeyInputSound: SystemSoundID] = [:]

    private init() {
        preloadCustomSounds()
    }

    deinit {
        for soundID in systemSoundIDs.values {
            AudioServicesDisposeSystemSoundID(soundID)
        }
    }

    func play(settings: EditorInputSoundSettings) {
        switch settings.mode {
        case .off:
            return
        case .custom:
            playCustomSound(settings.customSound)
        }
    }

    private func preloadCustomSounds() {
        for sound in CustomKeyInputSound.allCases {
            _ = systemSoundID(for: sound)
        }
    }

    private func playCustomSound(_ sound: CustomKeyInputSound) {
        guard let soundID = systemSoundID(for: sound) else {
            return
        }
        AudioServicesPlaySystemSound(soundID)
    }

    private func systemSoundID(for sound: CustomKeyInputSound) -> SystemSoundID? {
        if let cached = systemSoundIDs[sound] {
            return cached
        }
        let url = Bundle.main.url(
            forResource: sound.resourceName,
            withExtension: sound.resourceExtension
        )
        guard let url else {
            return nil
        }
        var soundID: SystemSoundID = 0
        let status = AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
        guard status == kAudioServicesNoError else {
            return nil
        }
        systemSoundIDs[sound] = soundID
        return soundID
    }
}
