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

private extension CreatorTopic {
    var toolName: String {
        switch self { case .captions: "Caption"; case .shots: "Shot list"; case .questions: "Opener" }
    }
    var prompt: String {
        switch self {
        case .captions: "What happened in your clip?"
        case .shots: "What would you like to film?"
        case .questions: "What will your room talk about?"
        }
    }
    var example: String {
        switch self {
        case .captions: "The last ferry pulling away at sunset"
        case .shots: "A morning at the neighborhood bakery"
        case .questions: "Unexpected finds on a weekend walk"
        }
    }
}

struct AITopicsPage: View {
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var topic = CreatorTopic.captions
    @State private var notes: [CreatorTopic: String] = [:]
    @FocusState private var editing: Bool

    private var idea: Binding<String> {
        let selected = topic
        return Binding(get: { notes[selected] ?? "" }, set: {
            notes[selected] = String(String.UnicodeScalarView($0.unicodeScalars.prefix(1200)))
        })
    }

    var body: some View {
        Page("AI Topics", back: false) {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("AI writing tools").font(.caption.bold()).foregroundStyle(Ink.onAccent.opacity(0.8))
                        Text(topic.prompt).font(.system(.title, design: .rounded).weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if !typeSize.isAccessibilitySize {
                        StudioArt(name: "Print-" + topic.rawValue).frame(width: 60, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                    }
                }
                FlowChoices(spacing: 6, lineSpacing: 0) {
                    ForEach(CreatorTopic.allCases) { tool in
                        Button { topic = tool } label: {
                            Text(tool.toolName).font(.subheadline.bold())
                                .foregroundStyle(topic == tool ? .white : Ink.onAccent)
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .background(topic == tool ? Ink.ground : Color.white.opacity(0.40), in: Capsule())
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(PaperPress()).accessibilityAddTraits(topic == tool ? .isSelected : [])
                    }
                }
                TextField("Describe your idea…", text: idea, axis: .vertical)
                    .lineLimit(2...5).focused($editing).tint(Ink.text)
                    .accessibilityLabel(topic.prompt).padding(13).foregroundStyle(Ink.text)
                    .background(Ink.ground, in: RoundedRectangle(cornerRadius: 12))
                Button {
                    editing = false
                    nav.push(.composeTopic(topic, idea.wrappedValue.trimmed))
                } label: {
                    HStack { Text("Review AI request"); Spacer(); Glyph(name: "topics", size: 21) }
                        .font(.headline).padding(.horizontal, 14).frame(minHeight: 47)
                        .foregroundStyle(.white).background(Ink.ground, in: Capsule())
                }.buttonStyle(PaperPress()).disabled(idea.wrappedValue.trimmed.isEmpty)
            }.padding(18).foregroundStyle(Ink.onAccent).paperCard(fill: Ink.lilac, radius: 22, edge: .clear)
            SectionName("Try a starting point")
            ForEach(CreatorTopic.allCases) { tool in
                Button {
                    editing = false
                    nav.push(.composeTopic(tool, tool.example))
                } label: {
                    HStack(spacing: 12) {
                        StudioArt(name: "Print-" + tool.rawValue)
                            .frame(width: 50, height: 54).clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tool.toolName).font(.caption.weight(.bold)).foregroundStyle(Ink.lilac)
                            Text(tool.example).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 2)
                        Glyph(name: "back", size: 12).rotationEffect(.degrees(180))
                    }.padding(.vertical, 4).contentShape(Rectangle())
                }.buttonStyle(PaperPress()).multilineTextAlignment(.leading)
            }
            RowAction(title: "Saved ideas", detail: String(CreatorTopic.allCases.filter { !(library.mine.drafts["topic." + $0.rawValue] ?? "").isEmpty }.count)) {
                nav.push(.savedTopics)
            }
        }
    }
}

struct TopicWorkshop: View {
    let topic: CreatorTopic
    var initialIdea: String? = nil
    @State private var opened = false
    @EnvironmentObject private var library: StudioLibrary
    @State private var idea = ""
    @State private var result = ""
    @State private var feedback: String?
    @State private var request: UUID?
    @State private var confirming = false
    @State private var replacing = false
    @State private var guide: WorkshopGuide?
    @State private var guideFailed = false
    @State private var guideAttempt = 0
    private var key: String { "topic." + topic.rawValue }

    var body: some View {
        Page(topic.title) {
            HStack(alignment: .center, spacing: 14) {
                StudioArt(name: "Print-" + topic.rawValue, fit: true)
                    .frame(width: 54, height: 72).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(topic.toolName).font(.caption.bold()).foregroundStyle(Ink.lilac)
                    Text(topic.prompt).font(.system(.title2, design: .rounded).bold())
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard(fill: Ink.selected)
            if let guide {
                Text(guide.instruction).hint()
                if idea.trimmed.isEmpty {
                    ActionLink("Try an example") { idea = guide.example }
                }
            } else if guideFailed { ActionLink("Reload workshop guide") { guideAttempt += 1 } }
            TextField("Your idea", text: Binding(get: { idea }, set: { value in
                idea = String(String.UnicodeScalarView(value.unicodeScalars.prefix(1200)))
                confirming = false
                replacing = false
                result = ""
                feedback = nil
            }), axis: .vertical).lineLimit(2...6).entryStyle()
                .disabled(request != nil)
            generationControls
            if !result.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("AI suggestion").font(.caption.bold()).foregroundStyle(Ink.onAccent)
                    Text(result).foregroundStyle(Ink.onAccent).textSelection(.enabled)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).paperCard(fill: Ink.lilac, edge: .clear)
            }
            FlowChoices {
                ActionLink(replacing ? "Replace saved idea" : "Save idea") {
                    let saved = library.mine.drafts[key]
                    if let saved, !saved.isEmpty, !replacing,
                       saved != idea.trimmed || (library.mine.drafts[key + ".result"] != nil && result.isEmpty) {
                        replacing = true
                        feedback = "You already have a saved idea in this workshop. Replace it with this one?"
                    } else if library.edit({ book in
                        book.drafts[key] = idea.trimmed
                        book.drafts[key + ".result"] = result.isEmpty ? nil : result
                    }) {
                        replacing = false
                        feedback = "Saved in Me → Topic ideas."
                    }
                }.disabled(idea.trimmed.isEmpty || request != nil)
                if replacing {
                    ActionLink("Keep previous idea") { replacing = false; feedback = nil }
                }
                if !idea.trimmed.isEmpty {
                    ShareLink(item: result.isEmpty ? idea : result) {
                        Text("Share idea").font(.subheadline.bold()).foregroundStyle(Ink.accent).frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
            }
            if let feedback { Text(feedback).hint() }
        }
        .onAppear {
            guard !opened else { return }
            opened = true
            idea = initialIdea ?? library.mine.drafts[key] ?? ""
            confirming = initialIdea?.trimmed.isEmpty == false
            result = initialIdea == nil ? (library.mine.drafts[key + ".result"] ?? "") : ""
        }
        .task(id: request) {
            guard let current = request else { return }
            do {
                let text = try await CloudWorkshop.generate(topic: topic, idea: idea.trimmed)
                guard !Task.isCancelled, request == current else { return }
                guard !text.trimmed.isEmpty else { throw StudioIssue("No suggestion came back. Try again with another detail.") }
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
                EmptyMessage(title: "No saved ideas yet", detail: "Start with a clip, then save your caption here.")
                Button("Write a caption") { nav.push(.topic(.captions)) }.buttonStyle(ConsoleButton())
            }
            ForEach(topics) { topic in
                RowAction(title: topic.title) { nav.push(.topic(topic)) }
                Text(library.mine.drafts["topic." + topic.rawValue] ?? "").hint()
            }
        }
    }
}
