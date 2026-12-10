import SwiftUI

enum CreatorTopic: String, CaseIterable, Identifiable {
    case captions, shots, questions
    var id: Self { self }

    var title: String {
        switch self {
        case .captions: return "Caption workshop"
        case .shots: return "Plan a short video"
        case .questions: return "Start a conversation"
        }
    }
}

private struct WorkshopGuide: Decodable {
    let instruction: String
    let example: String
}

private enum CloudWorkshop {
    private static func endpoint(_ path: String) -> URLRequest {
        var request = URLRequest(url: StudioConfiguration.projectURL.appendingPathComponent("functions/v1/creator-workshop/" + path))
        request.setValue(StudioConfiguration.publishableKey, forHTTPHeaderField: "apikey")
        request.timeoutInterval = 30
        return request
    }

    static func guide(for topic: CreatorTopic) async throws -> WorkshopGuide {
        struct Catalog: Decodable { let topics: [String: WorkshopGuide] }
        let (data, response) = try await StudioHTTP.session.data(for: endpoint("topics"))
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let guide = try JSONDecoder().decode(Catalog.self, from: data).topics[topic.rawValue] else {
            throw StudioIssue("The workshop guide is unavailable.")
        }
        return guide
    }

    // This random quota identifier rotates daily and is kept in the device-only Keychain.
    @MainActor private static func quotaID() throws -> UUID {
        struct QuotaID: Codable { let day: Int; let token: UUID }
        let day = Int(Date().timeIntervalSince1970 / 86400)
        let key = "workshop-quota-v1"
        if let data = try ProtectedRecord.load(key), let value = try? JSONDecoder().decode(QuotaID.self, from: data), value.day == day {
            return value.token
        }
        let next = QuotaID(day: day, token: UUID())
        try ProtectedRecord.save(JSONEncoder().encode(next), as: key)
        return next.token
    }

    static func generate(topic: CreatorTopic, idea: String) async throws -> String {
        struct Input: Encodable { let topic: String; let idea: String; let installation: UUID; let consent: Bool }
        struct Output: Decodable { let suggestion: String }
        var request = endpoint("suggest")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = try await quotaID()
        request.httpBody = try JSONEncoder().encode(Input(topic: topic.rawValue, idea: idea, installation: token, consent: true))
        let (data, response) = try await StudioHTTP.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 429 { throw StudioIssue("The suggestion limit has been reached. Try again later.") }
        guard status == 200 else { throw StudioIssue("The suggestion service is unavailable. Your idea is still here.") }
        return try JSONDecoder().decode(Output.self, from: data).suggestion
    }
}

struct AITopicsPage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var minimumCopyWidth: CGFloat = 200
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        Page("AI Topics", back: false) {
            HStack {
                Spacer()
                Button { nav.push(.savedTopics) } label: {
                    HStack(spacing: 7) { Glyph(name: "save", size: 16); Text("Saved ideas").font(.subheadline.bold()) }
                        .padding(.horizontal, 12).frame(minHeight: 44).background(Ink.selected, in: Capsule())
                }.buttonStyle(PaperPress())
            }
            Button { nav.push(.topic(.captions)) } label: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        workshopIntro.frame(minWidth: minimumCopyWidth, maxWidth: .infinity, alignment: .leading)
                        workshopArt(.captions).frame(width: 124)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        workshopArt(.captions, fit: true).frame(height: 140)
                        workshopIntro
                    }
                }
                .foregroundStyle(.white)
                .paperCard(fill: Ink.selected, radius: 20)
            }.buttonStyle(PaperPress())
            LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 145), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                ForEach([CreatorTopic.shots, .questions]) { topic in
                    Button { nav.push(.topic(topic)) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            workshopArt(topic, fit: true).aspectRatio(typeSize.isAccessibilitySize ? 1.8 : 1.1, contentMode: .fit)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(topic.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                                Text(topic == .shots ? "Plan three shots." : "Find an opening question.")
                                    .font(.caption).foregroundStyle(Ink.subtle).fixedSize(horizontal: false, vertical: true)
                            }.multilineTextAlignment(.leading).padding(12)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .paperCard()
                    }.buttonStyle(PaperPress())
                }
            }
        }
    }

    private var workshopIntro: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(CreatorTopic.captions.title).font(.system(.title2, design: .rounded).bold())
            Text("Turn a detail from your clip into a caption.").font(.subheadline)
            Glyph(name: "back", size: 15).rotationEffect(.degrees(180))
                .foregroundStyle(Ink.onAccent).frame(width: 36, height: 36).background(Ink.accent, in: Circle())
        }
        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func workshopArt(_ topic: CreatorTopic, fit: Bool = false) -> some View {
        Ink.ground.overlay {
            StudioArt(name: "Print-" + topic.rawValue, fit: fit)
        }.clipped().accessibilityHidden(true)
    }
}

struct TopicWorkshop: View {
    let topic: CreatorTopic
    @EnvironmentObject private var library: StudioLibrary
    @State private var idea = ""
    @State private var result = ""
    @State private var feedback: String?
    @State private var request: UUID?
    @State private var confirming = false
    @State private var guide: WorkshopGuide?
    @State private var guideFailed = false
    @State private var guideAttempt = 0
    private var key: String { "topic." + topic.rawValue }

    var body: some View {
        Page(topic.title) {
            if let guide {
                Text(guide.instruction)
                VStack(alignment: .leading, spacing: 6) {
                    SectionName("Example")
                    Text(guide.example).hint()
                }
            } else if guideFailed { ActionLink("Reload workshop guide") { guideAttempt += 1 } }
            TextField("Your idea", text: Binding(get: { idea }, set: { value in
                idea = String(String.UnicodeScalarView(value.unicodeScalars.prefix(1200)))
                confirming = false
                result = ""
                feedback = nil
            }), axis: .vertical).lineLimit(2...6).entryStyle()
                .disabled(request != nil)
            generationControls
            if !result.isEmpty {
                SectionName("AI suggestion")
                Text(result).textSelection(.enabled)
            }
            FlowChoices {
                ActionLink("Save to Me") {
                    if library.edit({ book in
                        book.drafts[key] = idea.trimmed
                        book.drafts[key + ".result"] = result.isEmpty ? nil : result
                    }) { feedback = "Saved in Me → Topic ideas." }
                }.disabled(idea.trimmed.isEmpty || request != nil)
                if !idea.trimmed.isEmpty {
                    ShareLink(item: result.isEmpty ? idea : result) {
                        Text("Share idea").font(.subheadline.bold()).foregroundStyle(Ink.accent).frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
            }
            if let feedback { Text(feedback).hint() }
        }
        .onAppear {
            idea = library.mine.drafts[key] ?? ""
            result = library.mine.drafts[key + ".result"] ?? ""
        }
        .task(id: request) {
            guard let current = request else { return }
            do {
                let text = try await CloudWorkshop.generate(topic: topic, idea: idea.trimmed)
                guard !Task.isCancelled, request == current else { return }
                result = text
            } catch {
                guard !Task.isCancelled, request == current else { return }
                feedback = (error as? StudioIssue)?.message ?? "Couldn’t reach the workshop. Your idea is still here."
            }
            if request == current { request = nil }
        }
        .task(id: guideAttempt) {
            guideFailed = false
            do { let value = try await CloudWorkshop.guide(for: topic); try Task.checkCancellation(); guide = value }
            catch { if !Task.isCancelled { guideFailed = true } }
        }
        .onDisappear { request = nil; confirming = false }
    }

    @ViewBuilder private var generationControls: some View {
        if confirming {
            Text("Send this idea to Groq?").font(.headline)
            Text("Supabase will forward the text above and the workshop task to Groq to generate one suggestion. Your profile, chats and photos stay on your device. You can keep writing here without sending.").hint()
            FlowChoices {
                Button("Send this idea to Groq") { confirming = false; feedback = nil; request = UUID() }
                    .buttonStyle(ConsoleButton())
                ActionLink("Keep on device") { confirming = false }
            }
        } else {
            Button(request == nil ? "Get an AI suggestion" : "Writing…") { confirming = true }
                .buttonStyle(ConsoleButton()).disabled(idea.trimmed.isEmpty || request != nil)
        }
    }
}

struct SavedTopicIdeas: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        let topics = CreatorTopic.allCases.filter { library.mine.drafts["topic." + $0.rawValue] != nil }
        Page("Topic ideas") {
            if topics.isEmpty {
                EmptyMessage(title: "No saved ideas yet", detail: "Open a workshop in AI Topics and save an idea here.")
            }
            ForEach(topics) { topic in
                RowAction(title: topic.title) { nav.push(.topic(topic)) }
                Text(library.mine.drafts["topic." + topic.rawValue] ?? "").hint()
            }
        }
    }
}
