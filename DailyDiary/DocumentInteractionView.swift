//
//  DocumentInteractionView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/25.
//

import UIKit
import SwiftUI

struct DocumentInteractionView: UIViewControllerRepresentable {
    let url: URL
    let onDismiss: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        DispatchQueue.main.async {
            let interaction = UIDocumentInteractionController(url: url)
            interaction.delegate = context.coordinator
            context.coordinator.interactionController = interaction
            interaction.presentOptionsMenu(from: controller.view.bounds, in: controller.view, animated: true)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        // No-op.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onDismiss: onDismiss)
    }

    final class Coordinator: NSObject, UIDocumentInteractionControllerDelegate {
        var interactionController: UIDocumentInteractionController?
        let onDismiss: () -> Void

        init(onDismiss: @escaping () -> Void) {
            self.onDismiss = onDismiss
        }

        func documentInteractionControllerDidDismissOptionsMenu(_ controller: UIDocumentInteractionController) {
            onDismiss()
        }
    }
}
