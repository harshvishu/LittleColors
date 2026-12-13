import SwiftUI
import UIKit

enum KeepsakeExportValidation {
    static func validate(url: URL, guidedAccess: Bool) throws {
        guard !guidedAccess else { throw GalleryError.guidedAccess }
        guard url.isFileURL, url.pathExtension.lowercased() == "png" else {
            throw GalleryError.export("The prepared PNG copy is unavailable.")
        }
        let type = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard type.isRegularFile == true, type.isSymbolicLink != true,
              FileManager.default.isReadableFile(atPath: url.path) else {
            throw GalleryError.export("The prepared PNG copy is unavailable.")
        }
    }
}

@MainActor
struct KeepsakeShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void
    let onError: (Error) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish, onError: onError) }

    func makeUIViewController(context: Context) -> GalleryExportHost {
        let coordinator = context.coordinator
        let host = GalleryExportHost()
        host.onBlocked = { coordinator.finish(error: GalleryError.guidedAccess) }
        host.presentExport = { host in
            do {
                try KeepsakeExportValidation.validate(url: url, guidedAccess: UIAccessibility.isGuidedAccessEnabled)
                let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                activity.excludedActivityTypes = [.saveToCameraRoll]
                activity.completionWithItemsHandler = { _, _, _, error in
                    Task { @MainActor in coordinator.finish(error: error) }
                }
                if let popover = activity.popoverPresentationController {
                    popover.sourceView = host.view
                    popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY,
                                                width: 1, height: 1)
                    popover.permittedArrowDirections = []
                }
                host.present(activity, animated: true)
                activity.presentationController?.delegate = coordinator
            } catch {
                coordinator.finish(error: error)
            }
        }
        return host
    }

    func updateUIViewController(_ uiViewController: GalleryExportHost, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIAdaptivePresentationControllerDelegate {
        private let onFinish: () -> Void
        private let onError: (Error) -> Void
        private var finished = false

        init(onFinish: @escaping () -> Void, onError: @escaping (Error) -> Void) {
            self.onFinish = onFinish
            self.onError = onError
        }

        func finish(error: Error? = nil) {
            guard !finished else { return }
            finished = true
            if let error { onError(error) }
            // A completed presentation is not a claim that a destination delivered the PNG.
            onFinish()
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish() }
    }
}

@MainActor
struct KeepsakeDocumentExporter: UIViewControllerRepresentable {
    let url: URL
    let onFinish: (Result<Bool, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> GalleryExportHost {
        let coordinator = context.coordinator
        let host = GalleryExportHost()
        host.onBlocked = { coordinator.finish(.failure(GalleryError.guidedAccess)) }
        host.presentExport = { host in
            do {
                try KeepsakeExportValidation.validate(url: url, guidedAccess: UIAccessibility.isGuidedAccessEnabled)
                let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
                picker.delegate = coordinator
                picker.shouldShowFileExtensions = true
                host.present(picker, animated: true)
                picker.presentationController?.delegate = coordinator
            } catch {
                coordinator.finish(.failure(error))
            }
        }
        return host
    }

    func updateUIViewController(_ uiViewController: GalleryExportHost, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        private let onFinish: (Result<Bool, Error>) -> Void
        private var finished = false

        init(onFinish: @escaping (Result<Bool, Error>) -> Void) { self.onFinish = onFinish }

        func finish(_ result: Result<Bool, Error>) {
            guard !finished else { return }
            finished = true
            onFinish(result)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            finish(.success(!urls.isEmpty))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(.success(false)) }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(.success(false)) }
    }
}

@MainActor
final class GalleryExportHost: UIViewController {
    var presentExport: ((GalleryExportHost) -> Void)?
    var onBlocked: (() -> Void)?
    private var started = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let progress = UIActivityIndicatorView(style: .medium)
        progress.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(progress)
        NSLayoutConstraint.activate([
            progress.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        progress.startAnimating()
        NotificationCenter.default.addObserver(self, selector: #selector(guidedAccessChanged),
                                               name: UIAccessibility.guidedAccessStatusDidChangeNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        guard !UIAccessibility.isGuidedAccessEnabled else {
            onBlocked?()
            return
        }
        presentExport?(self)
    }

    @objc private func guidedAccessChanged() {
        guard UIAccessibility.isGuidedAccessEnabled else { return }
        // The system can change protection after the parent prepared an export.
        onBlocked?()
        presentedViewController?.dismiss(animated: false)
    }
}
