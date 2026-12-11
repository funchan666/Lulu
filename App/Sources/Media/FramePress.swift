import AVFoundation
import CryptoKit
import SwiftUI

/// The same source clip can be re-imported, trimmed differently in the press, and printed again.
enum FramePress {
    static let firstPrintCost = 3

    static func reelReceipt(for url: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var digest = SHA256()
        while let part = try handle.read(upToCount: 512 * 1024), !part.isEmpty {
            try Task.checkCancellation()
            digest.update(data: part)
        }
        return "frame-press-" + digest.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

private struct FrameSelection: Equatable {
    let clip: URL?
    let percentages: [Int]
}

private struct FilmStill {
    let image: CGImage
    let time: String

    static func proof(for selection: FrameSelection) async throws -> [Self] {
        guard let url = selection.clip else { return [] }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw StudioIssue("This clip has no readable duration.") }
        let printer = AVAssetImageGenerator(asset: asset)
        printer.appliesPreferredTrackTransform = true
        printer.maximumSize = CGSize(width: 1000, height: 1000)
        printer.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        printer.requestedTimeToleranceAfter = printer.requestedTimeToleranceBefore
        var stills: [Self] = []
        for percentage in selection.percentages {
            try Task.checkCancellation()
            let moment = CMTime(seconds: duration * Double(percentage) / 100, preferredTimescale: 600)
            let frame = try await printer.image(at: moment)
            let elapsed = frame.actualTime.seconds
            guard elapsed.isFinite else { throw StudioIssue("One of these frames could not be read.") }
            let tenths = Int(max(0, elapsed) * 10)
            stills.append(Self(image: frame.image, time: String(format: "%d:%02d.%d", tenths / 600, tenths / 10 % 60, tenths % 10)))
        }
        return stills
    }
}

private struct PrintedContactSheet: View {
    let stills: [FilmStill]
    let printTitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(printTitle.isEmpty ? "Three frames" : printTitle)
                .font(.custom("DMSerifText-Italic", size: 26)).lineLimit(2)
            ForEach(stills.indices, id: \.self) { index in
                HStack(alignment: .bottom, spacing: 10) {
                    Image(decorative: stills[index].image, scale: 1)
                        .resizable().scaledToFit().frame(width: 267, height: 153)
                        .background(Color(red: 0.10, green: 0.08, blue: 0.14))
                    Text(stills[index].time).font(.custom("BarlowSemiCondensed-SemiBold", size: 14))
                }
            }
            Text("Lulu   /   Frame press").font(.custom("Barlow-Regular", size: 14))
        }
        .padding(16).frame(width: 360, alignment: .leading)
        .foregroundStyle(Color(red: 0.15, green: 0.10, blue: 0.20))
        .background(Color(red: 0.95, green: 0.92, blue: 0.99))
    }
}

struct FramePressPage: View {
    let privatePostID: UUID?
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var importedClip: PickedMedia?
    @State private var positions = [10, 50, 90]
    @State private var selectedFrame = 0
    @State private var printTitle = ""
    @State private var frames: [FilmStill] = []
    @State private var decodedSelection: FrameSelection?
    @State private var identifiedURL: URL?
    @State private var receipt: String?
    @State private var confirming = false
    @State private var printPreview: UIImage?
    @State private var savedPrint: URL?
    @State private var frameIssue: String?
    @State private var fileIssue: String?
    @State private var saveIssue: String?
    @State private var retry = 0

    private var sourceURL: URL? {
        if let importedClip { return importedClip.file }
        guard let post = library.mine.posts.first(where: { $0.id == privatePostID }),
              post.media.kind == .movie else { return nil }
        return MediaCabinet.url(post.media)
    }
    private var selection: FrameSelection { .init(clip: sourceURL, percentages: positions) }
    private var alreadyPrinted: Bool { receipt.map { id in library.mine.coins.contains { $0.id == id } } ?? false }
    private var proofReady: Bool { sourceURL != nil && identifiedURL == sourceURL && decodedSelection == selection && frames.count == 3 }

    var body: some View {
        Page("Frame press") {
            VStack(alignment: .leading, spacing: 0) {
                StudioArt(name: "ContactPrinterBench").frame(maxWidth: .infinity).frame(height: 142).clipped().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("One clip, three frames").font(Ink.title(29))
                    Text("Pick three stills from your clip and print them together with their timecodes.").hint()
                }.padding(14)
            }.paperCard(radius: 16).clipShape(RoundedRectangle(cornerRadius: 16))
            MediaPickerActions(videoLibraryOnly: true) { clip in
                importedClip = clip
                positions = [10, 50, 90]; selectedFrame = 0; printTitle = ""
            }
            if sourceURL != nil {
                if let issue = fileIssue ?? frameIssue {
                    Text(issue).hint()
                    ActionLink("Read clip again") { retry += 1 }
                } else if !proofReady { ResourceActivity("Reading your clip…") }
                if frames.count == 3, decodedSelection?.clip == sourceURL {
                    Text("Choose a frame to adjust").font(Ink.sectionHeading)
                    HStack(spacing: 6) {
                        ForEach(frames.indices, id: \.self) { index in
                            Button {
                                selectedFrame = index
                            } label: {
                                VStack(spacing: 4) {
                                    Image(decorative: frames[index].image, scale: 1).resizable().scaledToFit()
                                        .frame(maxWidth: .infinity).frame(height: 70)
                                    Text(frames[index].time).font(.caption.monospacedDigit())
                                }.padding(4).frame(maxWidth: .infinity)
                                    .paperCard(fill: selectedFrame == index ? Ink.selected : Ink.panel, radius: 9)
                            }.buttonStyle(PaperPress()).accessibilityLabel("Frame \(index + 1), \(frames[index].time)")
                                .accessibilityAddTraits(selectedFrame == index ? .isSelected : [])
                        }
                    }
                    let lower = selectedFrame == 0 ? 1 : positions[selectedFrame - 1] + 1
                    let upper = selectedFrame == 2 ? 99 : positions[selectedFrame + 1] - 1
                    FlowChoices {
                        ActionLink("Earlier") { positions[selectedFrame] = max(lower, positions[selectedFrame] - 5) }
                            .disabled(positions[selectedFrame] <= lower)
                        ActionLink("Later") { positions[selectedFrame] = min(upper, positions[selectedFrame] + 5) }
                            .disabled(positions[selectedFrame] >= upper)
                    }
                    TextField("Print title (optional)", text: $printTitle).entryStyle()
                        .onChange(of: printTitle) { _, title in
                            if title.count > 70 { printTitle = String(title.prefix(70)) }
                            confirming = false; savedPrint = nil; printPreview = nil
                        }
                }
                if proofReady {
                    if let printPreview {
                        Image(uiImage: printPreview).resizable().scaledToFit()
                            .frame(maxWidth: 360).accessibilityLabel("Print preview with three selected frames and their timecodes")
                        ActionLink("Close preview") { self.printPreview = nil }
                    } else {
                        ActionLink("Preview print") { printPreview = renderPrint() }
                    }
                }
                if let savedPrint {
                    Text("Saved to your photo album.").hint()
                    FlowChoices {
                        ShareLink(item: savedPrint) { Text("Share print").font(Ink.actionLabel) }.buttonStyle(PaperPress())
                        ActionLink("Open album") { nav.push(.album) }
                    }
                } else if proofReady {
                    if alreadyPrinted {
                        Button("Save print to album") { savePrint() }.buttonStyle(ConsoleButton())
                    } else if confirming {
                        Text("Save this print to your album for \(FramePress.firstPrintCost) coins? Later prints of this clip are included.").hint()
                        FlowChoices {
                            Button("Spend \(FramePress.firstPrintCost) coins and save") { savePrint() }.buttonStyle(ConsoleButton())
                            ActionLink("Cancel") { confirming = false }
                        }
                    } else if library.mine.balance < FramePress.firstPrintCost {
                        Text("Your balance is \(library.mine.balance) coins. The first print of this clip costs \(FramePress.firstPrintCost).").hint()
                        ActionLink("Open wallet") { nav.push(.wallet) }
                    } else {
                        Button("Print this clip · \(FramePress.firstPrintCost) coins") { confirming = true }.buttonStyle(ConsoleButton())
                    }
                }
                if let saveIssue { Text(saveIssue).hint() }
            }
            Text("Preview for free. The first saved print from each clip costs \(FramePress.firstPrintCost) coins. Reprints of the same file are free.").hint()
        }
        .task(id: sourceURL) { await identifyClip() }
        .task(id: selection) { await readFrames() }
        .task(id: retry) { if retry > 0 { await identifyClip(); await readFrames() } }
        .onChange(of: selection) { _, _ in confirming = false; savedPrint = nil; printPreview = nil; saveIssue = nil }
    }

    private func identifyClip() async {
        receipt = nil; identifiedURL = nil; fileIssue = nil
        guard let clip = sourceURL else { return }
        do {
            let key = try await FramePress.reelReceipt(for: clip)
            guard !Task.isCancelled, sourceURL == clip else { return }
            receipt = key; identifiedURL = clip
        } catch { if !Task.isCancelled, sourceURL == clip { fileIssue = "This video file could not be opened." } }
    }

    private func readFrames() async {
        let requested = selection
        frameIssue = nil
        do {
            let proof = try await FilmStill.proof(for: requested)
            guard !Task.isCancelled, selection == requested else { return }
            frames = proof; decodedSelection = requested
        } catch {
            if !Task.isCancelled, selection == requested {
                frames = []; decodedSelection = nil; frameIssue = "These frames could not be read. Try another clip."
            }
        }
    }

    @MainActor private func renderPrint() -> UIImage? {
        let renderer = ImageRenderer(content: PrintedContactSheet(stills: frames, printTitle: printTitle.trimmed))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    @MainActor private func savePrint() {
        guard proofReady, let owner = library.actorID, let receipt, alreadyPrinted || confirming, savedPrint == nil else { return }
        confirming = false; saveIssue = nil
        guard let data = renderPrint()?.jpegData(compressionQuality: 0.89) else {
            saveIssue = "The print could not be prepared. No coins were spent."; return
        }
        do {
            let photo = try MediaCabinet.saveContactPrint(data, owner: owner)
            let saved = library.edit { book in
                if !book.coins.contains(where: { $0.id == receipt }) {
                    guard book.balance >= FramePress.firstPrintCost else { throw StudioIssue("Your balance is too low for this print.") }
                    book.coins.append(CoinEntry(id: receipt, delta: -FramePress.firstPrintCost, reason: "Frame press · first print from clip"))
                }
                book.album.insert(photo, at: 0)
            }
            if saved { savedPrint = MediaCabinet.url(photo) }
            else { MediaCabinet.discard(photo); saveIssue = "The print was not saved. No coins were spent." }
        } catch { saveIssue = "The album could not save this print. No coins were spent." }
    }
}
