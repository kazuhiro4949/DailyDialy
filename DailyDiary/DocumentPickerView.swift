//
//  DocumentPickerView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit
#if targetEnvironment(macCatalyst)
import AppKit
#endif

#if targetEnvironment(macCatalyst)
struct DocumentPickerView: NSViewControllerRepresentable {
    let initialDirectory: URL?
    let onPick: (URL?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeNSViewController(context: Context) -> NSViewController {
        NSViewController()
    }

    func updateNSViewController(_ nsViewController: NSViewController, context: Context) {
        guard !context.coordinator.didPresent else { return }
        context.coordinator.didPresent = true
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = initialDirectory
        panel.begin { response in
            if response == .OK {
                onPick(panel.url)
            } else {
                onPick(nil)
            }
        }
    }

    final class Coordinator: NSObject {
        let onPick: (URL?) -> Void
        var didPresent = false

        init(onPick: @escaping (URL?) -> Void) {
            self.onPick = onPick
        }
    }
}
#else

struct DocumentPickerView: UIViewControllerRepresentable {
    let initialDirectory: URL?
    let onPick: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        if #available(iOS 16.0, *) {
            picker.directoryURL = initialDirectory
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        // No-op.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL?) -> Void

        init(onPick: @escaping (URL?) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick(nil)
        }
    }
}
#endif