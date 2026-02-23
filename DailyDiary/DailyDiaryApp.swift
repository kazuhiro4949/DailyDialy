//
//  DailyDiaryApp.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI
import UIKit

@main
struct DailyDiaryApp: App {
    init() {
        let key = "EditorSettings.horizontalPadding"
        if UserDefaults.standard.object(forKey: key) == nil {
            let defaultValue: Double = UIDevice.current.userInterfaceIdiom == .pad ? 80 : 0
            UserDefaults.standard.set(defaultValue, forKey: key)
        }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.shadowColor = .clear
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
