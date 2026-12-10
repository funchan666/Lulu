import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum CaptureGate {
    static func request(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }
}

private enum AcquisitionRoute { case library, camera, movie }

private struct SourceRequest: Identifiable {
    let id = UUID()
    let route: AcquisitionRoute
    let owner: String
}

struct MediaPickerActions: View {
    var movies = false
    let receive: (PickedMedia) -> Void
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.openURL) private var openURL
    @State private var route: SourceRequest?
    @State private var busy = false
    @State private var message: String?
    @State private var needsSettings = false
    @State private var permission: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FlowChoices {
                ActionLink("Photo library") { openLibrary() }
                ActionLink("Take photo") { openCamera(movie: false) }
                if movies { ActionLink("Record clip") { openCamera(movie: true) } }
            }
            if busy { Text("Preparing media…").hint() }
            if let message { Text(message).hint() }
            if needsSettings { ActionLink("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } }
        }
        .disabled(busy)
        .sheet(item: $route) { selected in
            if selected.route == .library {
                PhotoSource(movies: movies, picked: { accept($0, request: selected) }, cancel: { cancel(selected) })
            } else {
                CameraSource(movie: selected.route == .movie, picked: { accept($0, request: selected) }, cancel: { cancel(selected) })
            }
        }
        .onDisappear { permission?.cancel() }
    }

    private func openLibrary() {
        guard let owner = library.actorID else { return }
        message = nil
        needsSettings = false
        route = SourceRequest(route: .library, owner: owner)
    }

    private func openCamera(movie: Bool) {
        guard !busy, let key = library.actorID else { return }
        message = nil
        needsSettings = false
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { message = "Camera unavailable. Choose Photo library."; return }
        busy = true
        permission = Task { @MainActor in
            let camera = await CaptureGate.request(.video)
            let sound = movie && camera ? await CaptureGate.request(.audio) : true
            guard !Task.isCancelled, library.actorID == key else { busy = false; return }
            busy = false
            if camera && sound { route = SourceRequest(route: movie ? .movie : .camera, owner: key) }
            else {
                needsSettings = true
                message = movie ? "Allow camera and microphone access in Settings to record." : "Allow camera access in Settings to take a photo."
            }
        }
    }

    private func accept(_ result: Result<PickedMedia, Error>, request: SourceRequest) {
        guard route?.id == request.id else { return }
        route = nil
        guard request.owner == library.actorID else { return }
        switch result { case .success(let item): receive(item)
        case .failure(let error): message = error.localizedDescription }
    }

    private func cancel(_ request: SourceRequest) { if route?.id == request.id { route = nil } }
}

private struct PhotoSource: UIViewControllerRepresentable {
    let movies: Bool
    let picked: (Result<PickedMedia, Error>) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var options = PHPickerConfiguration(photoLibrary: .shared())
        options.filter = movies ? .any(of: [.images, .videos]) : .images
        options.selectionLimit = 1
        let controller = PHPickerViewController(configuration: options)
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoSource
        init(_ parent: PhotoSource) { self.parent = parent }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else { parent.cancel(); return }
            let isMovie = parent.movies && provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
            let type = isMovie ? UTType.movie : .image
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [parent] url, error in
                let result = Result<PickedMedia, Error> {
                    if let error { throw error }
                    guard let url else { throw StudioIssue("The selected item could not be read.") }
                    // The provider owns this URL only until its callback returns.
                    return try MediaCabinet.stage(url, kind: isMovie ? .movie : .image)
                }
                DispatchQueue.main.async { parent.picked(result) }
            }
        }
    }
}

private struct CameraSource: UIViewControllerRepresentable {
    let movie: Bool
    let picked: (Result<PickedMedia, Error>) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [movie ? UTType.movie.identifier : UTType.image.identifier]
        picker.cameraCaptureMode = movie ? .video : .photo
        picker.videoMaximumDuration = 60
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraSource
        init(_ parent: CameraSource) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.cancel() }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let movie = info[.mediaURL] as? URL
            let image = info[.originalImage] as? UIImage
            DispatchQueue.global(qos: .userInitiated).async { [parent] in
                let result = Result<PickedMedia, Error> {
                    if let movie { return try MediaCabinet.stage(movie, kind: .movie) }
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
                    defer { try? FileManager.default.removeItem(at: url) }
                    guard let data = image?.jpegData(compressionQuality: 0.94) else { throw StudioIssue("The camera returned no photo.") }
                    try data.write(to: url)
                    return try MediaCabinet.stage(url, kind: .image)
                }
                DispatchQueue.main.async { parent.picked(result) }
            }
        }
    }
}
