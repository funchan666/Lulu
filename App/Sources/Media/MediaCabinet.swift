import AVFoundation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

final class PickedMedia: Identifiable {
    let id = UUID()
    let file: URL
    let poster: URL?
    let kind: AttachmentKind
    private let directory: URL

    init(file: URL, poster: URL?, kind: AttachmentKind, directory: URL) {
        self.file = file
        self.poster = poster
        self.kind = kind
        self.directory = directory
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

enum MediaCabinet {
    private static let root = LibraryLocation.directory.appending(path: "Media", directoryHint: .isDirectory)

    static func clearAbandonedPicks() {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil) else { return }
        for url in contents where url.lastPathComponent.hasPrefix("lulu-pick-") {
            let suffix = String(url.lastPathComponent.dropFirst("lulu-pick-".count))
            if UUID(uuidString: suffix) != nil { try? fm.removeItem(at: url) }
        }
    }

    static func directory(_ owner: String) throws -> URL {
        guard UUID(uuidString: owner) != nil else { throw StudioIssue("Select an account to save media.") }
        return root.appendingPathComponent(owner, isDirectory: true)
    }

    static func url(_ attachment: Attachment, poster: Bool = false) -> URL? {
        guard let name = poster ? attachment.poster : attachment.file,
              name == URL(fileURLWithPath: name).lastPathComponent, name != ".", name != "..", !name.isEmpty,
              let dir = try? directory(attachment.owner) else { return nil }
        return dir.appendingPathComponent(name)
    }

    static func stage(_ source: URL, kind: AttachmentKind) throws -> PickedMedia {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("lulu-pick-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            let limit = kind == .image ? 32_000_000 : 250_000_000
            let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= limit else { throw StudioIssue("Choose a smaller, readable media file.") }
            if kind == .image {
                let target = directory.appendingPathComponent("image.jpg")
                guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
                      let thumb = CGImageSourceCreateThumbnailAtIndex(input, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 1920] as CFDictionary),
                      let data = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.86)
                else { throw StudioIssue("This image format could not be opened.") }
                try data.write(to: target, options: .atomic)
                return PickedMedia(file: target, poster: nil, kind: kind, directory: directory)
            }
            let ext = source.pathExtension.lowercased()
            guard !ext.isEmpty, ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), ext.count <= 8 else {
                throw StudioIssue("This file type is not supported.")
            }
            let target = directory.appendingPathComponent("source." + ext)
            try FileManager.default.copyItem(at: source, to: target)
            var cover: URL?
            if kind == .movie {
                let frames = AVAssetImageGenerator(asset: AVURLAsset(url: target))
                frames.appliesPreferredTrackTransform = true
                frames.maximumSize = CGSize(width: 1440, height: 1440)
                frames.requestedTimeToleranceBefore = .zero
                frames.requestedTimeToleranceAfter = .zero
                let first: CGImage
                do {
                    first = try frames.copyCGImage(at: .zero, actualTime: nil)
                } catch {
                    // Some recordings start after time zero. Use their first decodable frame.
                    frames.requestedTimeToleranceAfter = .positiveInfinity
                    first = try frames.copyCGImage(at: .zero, actualTime: nil)
                }
                let destination = directory.appendingPathComponent("first.jpg")
                guard let data = UIImage(cgImage: first).jpegData(compressionQuality: 0.84) else { throw StudioIssue("The first video frame could not be read.") }
                try data.write(to: destination)
                cover = destination
            }
            return PickedMedia(file: target, poster: cover, kind: kind, directory: directory)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func save(_ pick: PickedMedia, owner: String) throws -> Attachment {
        let dir = try directory(owner)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        let key = UUID().uuidString
        let item = Attachment(owner: owner, file: key + "." + pick.file.pathExtension, kind: pick.kind, poster: pick.poster == nil ? nil : key + "-first.jpg", added: Date())
        guard let final = url(item) else { throw StudioIssue("A media destination could not be created.") }
        do {
            try FileManager.default.copyItem(at: pick.file, to: final)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: final.path)
            if let cover = pick.poster, let dest = url(item, poster: true) {
                try FileManager.default.copyItem(at: cover, to: dest)
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: dest.path)
            }
            return item
        } catch { discard(item); throw error }
    }

    static func saveContactPrint(_ jpeg: Data, owner: String) throws -> Attachment {
        let directory = try directory(owner)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        let photo = Attachment(owner: owner, file: "contact-print-" + UUID().uuidString + ".jpg",
                               kind: .image, poster: nil, added: Date())
        try jpeg.write(to: directory.appendingPathComponent(photo.file), options: [.atomic, .completeFileProtection])
        return photo
    }

    static func discard(_ item: Attachment) {
        for url in [url(item), url(item, poster: true)].compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
    }

    static func erase(owner: String) throws {
        let dir = try directory(owner)
        if FileManager.default.fileExists(atPath: dir.path) { try FileManager.default.removeItem(at: dir) }
    }
}
