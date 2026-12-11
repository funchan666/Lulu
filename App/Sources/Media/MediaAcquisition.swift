import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum CapturePermission {
    case ready, declined, cancelled
    case previouslyDenied(AVMediaType), restricted(AVMediaType)

    @MainActor static func check(_ inputs: [AVMediaType]) async -> Self {
        for input in inputs {
            switch AVCaptureDevice.authorizationStatus(for: input) {
            case .denied: return .previouslyDenied(input)
            case .restricted: return .restricted(input)
            case .authorized, .notDetermined: break
            @unknown default: return .restricted(input)
            }
        }
        for input in inputs {
            guard !Task.isCancelled else { return .cancelled }
            switch AVCaptureDevice.authorizationStatus(for: input) {
            case .authorized: continue
            case .notDetermined:
                if !(await AVCaptureDevice.requestAccess(for: input)) { return .declined }
            default: return .declined
            }
        }
        return .ready
    }
}

private enum AcquisitionRoute { case library, photos, videos, camera, movie }

private struct SourceRequest: Identifiable {
    let id = UUID()
    let route: AcquisitionRoute
    let owner: String
}

struct MediaPickerActions: View {
    var movies = false
    var postComposer = false
    var profilePhoto = false
    var privateAlbum = false
    var videoLibraryOnly = false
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
            if videoLibraryOnly {
                sourceButton("Choose a video", glyph: "feed") { openLibrary(.videos) }
            } else if postComposer {
                VStack(alignment: .leading, spacing: 12) {
                    sourceGroup("From your library", photo: "Choose photo", video: "Choose video", camera: false)
                    sourceGroup("Use the camera", photo: "Take photo", video: "Record video", camera: true)
                }
            } else if privateAlbum {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { albumSources }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { albumSources }
                }
            } else if profilePhoto {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 8)], spacing: 8) {
                    sourceButton("Choose photo", glyph: "plus") { openLibrary(.photos) }
                    sourceButton("Take photo", glyph: "member") { openCamera(movie: false) }
                }
            } else {
                FlowChoices {
                    ActionLink("Photo library") { openLibrary(.library) }
                    ActionLink("Take photo") { openCamera(movie: false) }
                    if movies { ActionLink("Record clip") { openCamera(movie: true) } }
                }
            }
            if busy { Text("Preparing media…").hint() }
            if let message { Text(message).hint() }
            if needsSettings { ActionLink("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } }
        }
        .disabled(busy)
        .sheet(item: $route) { selected in
            if [.photos, .videos, .library].contains(selected.route) {
                PhotoSource(keepOriginalVideo: videoLibraryOnly, filter: selected.route == .videos ? .videos : (selected.route == .library && movies ? .any(of: [.images, .videos]) : .images), allowsMovie: selected.route == .videos || (selected.route == .library && movies), picked: { accept($0, request: selected) }, cancel: { cancel(selected) })
            } else {
                CameraSource(movie: selected.route == .movie, preferFrontCamera: profilePhoto, picked: { accept($0, request: selected) }, cancel: { cancel(selected) })
            }
        }
        .onDisappear { permission?.cancel() }
    }

    @ViewBuilder private var albumSources: some View {
        Button { openLibrary(.photos) } label: {
            HStack(spacing: 8) {
                Glyph(name: "plus", size: 16)
                Text("Choose photo")
            }
        }.buttonStyle(ConsoleButton())
        Button { openCamera(movie: false) } label: {
            Text("Take photo").font(Ink.actionLabel)
                .foregroundStyle(Ink.link)
                .padding(.horizontal, 12).frame(minHeight: 46)
                .contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

    private func sourceGroup(_ title: String, photo: String, video: String, camera: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.subtle)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8)], spacing: 8) {
                sourceButton(photo, glyph: "plus") { if camera { openCamera(movie: false) } else { openLibrary(.photos) } }
                sourceButton(video, glyph: "feed") { if camera { openCamera(movie: true) } else { openLibrary(.videos) } }
            }
        }
    }

    private func sourceButton(_ title: String, glyph: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Glyph(name: glyph, size: 20)
                Text(title).font(.subheadline.bold()).multilineTextAlignment(.leading)
            }.padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .paperCard(radius: 12)
        }.buttonStyle(PaperPress())
    }

    private func openLibrary(_ source: AcquisitionRoute) {
        guard let owner = library.actorID else { return }
        message = nil
        needsSettings = false
        route = SourceRequest(route: source, owner: owner)
    }

    private func openCamera(movie: Bool) {
        guard !busy, let key = library.actorID else { return }
        message = nil
        needsSettings = false
        let mediaType = movie ? UTType.movie.identifier : UTType.image.identifier
        guard UIImagePickerController.isSourceTypeAvailable(.camera),
              UIImagePickerController.availableMediaTypes(for: .camera)?.contains(mediaType) == true else {
            message = "Camera unavailable. Choose media from your library instead."
            return
        }
        busy = true
        permission = Task { @MainActor in
            let access = await CapturePermission.check(movie ? [.video, .audio] : [.video])
            busy = false
            guard !Task.isCancelled, library.actorID == key else { return }
            switch access {
            case .ready: route = SourceRequest(route: movie ? .movie : .camera, owner: key)
            case .declined, .cancelled: break
            case .previouslyDenied(let input):
                message = input == .audio ? "Recording with sound is unavailable while microphone access is off." : "The camera is unavailable while camera access is off."
                needsSettings = true
            case .restricted(let input):
                message = input == .audio ? "Microphone access is restricted." : "Camera access is restricted."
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
    let keepOriginalVideo: Bool
    let filter: PHPickerFilter
    let allowsMovie: Bool
    let picked: (Result<PickedMedia, Error>) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var options = PHPickerConfiguration(photoLibrary: .shared())
        options.filter = filter
        if keepOriginalVideo { options.preferredAssetRepresentationMode = .current }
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
            let isMovie = parent.allowsMovie && provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
            let type = isMovie ? UTType.movie : .image
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [parent] url, error in
                let result = Result<PickedMedia, Error> {
                    if let error { throw error }
                    guard let url else { throw StudioIssue("The selected item could not be read.") }
                    return try MediaCabinet.stage(url, kind: isMovie ? .movie : .image)
                }
                DispatchQueue.main.async { parent.picked(result) }
            }
        }
    }
}

private struct CameraSource: UIViewControllerRepresentable {
    let movie: Bool
    let preferFrontCamera: Bool
    let picked: (Result<PickedMedia, Error>) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [movie ? UTType.movie.identifier : UTType.image.identifier]
        if preferFrontCamera, UIImagePickerController.isCameraDeviceAvailable(.front) {
            picker.cameraDevice = .front
        }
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
