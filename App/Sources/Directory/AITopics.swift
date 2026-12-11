import SwiftUI

enum CreatorTopic: String, CaseIterable, Identifiable {
    case captions, shots, questions
    var id: Self { self }
    static let suggestionCost = 5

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

    static func guides() async throws -> [String: WorkshopGuide] {
        struct Catalog: Decodable { let topics: [String: WorkshopGuide] }
        let (data, response) = try await StudioHTTP.session.data(for: endpoint("topics"))
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              !data.isEmpty else {
            throw StudioIssue("The workshop guide is unavailable.")
        }
        let guides = try JSONDecoder().decode(Catalog.self, from: data).topics
        guard CreatorTopic.allCases.allSatisfy({ guides[$0.rawValue]?.example.trimmed.isEmpty == false }) else {
            throw StudioIssue("The workshop guide is unavailable.")
        }
        return guides
    }

    static func guide(for topic: CreatorTopic) async throws -> WorkshopGuide {
        let guides = try await Self.guides()
        guard let guide = guides[topic.rawValue] else { throw StudioIssue("The workshop guide is unavailable.") }
        return guide
    }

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

}

struct AITopicsPage: View {
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var topic = CreatorTopic.captions
    @State private var examples: [String: WorkshopGuide] = [:]
    @State private var guideFailed = false
    @State private var guideAttempt = 0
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
            TabHeading(title: "Create with AI") {
                GlyphButton(name: "save", label: "Saved ideas") { nav.push(.savedTopics) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 180 : 88), spacing: 8)], spacing: 10) {
                ForEach(CreatorTopic.allCases) { tool in
                    Button { topic = tool } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Color.clear.aspectRatio(1.05, contentMode: .fit)
                                .overlay { StudioArt(name: "Print-" + tool.rawValue).accessibilityHidden(true) }
                                .clipped()
                            Text(tool.toolName).font(.subheadline.weight(tool == topic ? .bold : .medium))
                                .foregroundStyle(tool == topic ? Ink.onAccent : Ink.subtle)
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(tool == topic ? Ink.lilac : Ink.panel)
                        }.paperCard(radius: 12, edge: tool == topic ? Ink.lilac : Ink.rule.opacity(0.45))
                            .contentShape(Rectangle())
                    }.buttonStyle(PaperPress()).accessibilityAddTraits(topic == tool ? .isSelected : [])
                }
            }
            VStack(alignment: .leading, spacing: 13) {
                Text("Each AI suggestion costs \(CreatorTopic.suggestionCost) coins. You can write and save your own ideas for free.").hint()
                Text(topic.prompt).font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                TextField("Describe your idea…", text: idea, axis: .vertical)
                    .lineLimit(3...6).focused($editing).accessibilityLabel(topic.prompt)
                    .entryStyle()
                if idea.wrappedValue.trimmed.isEmpty, let example = examples[topic.rawValue]?.example {
                    Button {
                        idea.wrappedValue = example
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Use an example").font(.caption.bold()).foregroundStyle(Ink.link)
                            Text(example).font(.subheadline)
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }.multilineTextAlignment(.leading).buttonStyle(PaperPress())
                } else if idea.wrappedValue.trimmed.isEmpty && guideFailed {
                    ActionLink("Reload examples") { guideAttempt += 1 }
                }
                Button {
                    editing = false
                    nav.push(.composeTopic(topic, idea.wrappedValue.trimmed))
                } label: {
                    HStack { Text("Review AI request"); Spacer(); Glyph(name: "topics", size: 20) }
                }.buttonStyle(ConsoleButton(filled: !idea.wrappedValue.trimmed.isEmpty))
                    .disabled(idea.wrappedValue.trimmed.isEmpty)
            }.padding(.vertical, 8)
            let draftCount = CreatorTopic.allCases.filter { !(library.mine.drafts["topic." + $0.rawValue] ?? "").isEmpty }.count
            RowAction(title: "Saved ideas", detail: String(draftCount + (library.mine.workshopSuggestions?.count ?? 0))) {
                nav.push(.savedTopics)
            }
        }.task(id: guideAttempt) {
            guideFailed = false
            do {
                let updated = try await CloudWorkshop.guides()
                try Task.checkCancellation()
                examples = updated
            } catch {
                guard !Task.isCancelled else { return }
                examples = [:]
                guideFailed = true
            }
        }
    }
}

struct TopicWorkshop: View {
    let topic: CreatorTopic
    var initialIdea: String? = nil
    @EnvironmentObject private var nav: DeskNavigation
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
                    Text(topic.toolName).font(.caption.bold()).foregroundStyle(Ink.link)
                    Text(topic.prompt).font(.system(.title2, design: .rounded).bold())
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard(fill: Ink.selected)
            if let guide {
                Text(guide.instruction).hint()
                if idea.trimmed.isEmpty {
                    ActionLink("Try an example", icon: .topics) { idea = guide.example }
                }
            } else if guideFailed {
                ActionLink("Reload workshop guide") { guideAttempt += 1 }
            } else { ResourceActivity("Loading workshop guide…") }
            TextField("Your idea", text: Binding(get: { idea }, set: { value in
                idea = String(String.UnicodeScalarView(value.unicodeScalars.prefix(1200)))
                confirming = false
                replacing = false
                result = ""
                feedback = nil
            }), axis: .vertical).lineLimit(2...6).entryStyle()
                .disabled(request != nil)
            generationControls
            if let feedback { Text(feedback).hint() }
            if !result.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("AI suggestion").font(.caption.bold()).foregroundStyle(Ink.onAccent)
                    Text(result).foregroundStyle(Ink.onAccent).textSelection(.enabled)
                    Text("Review the wording and facts before sharing.").font(.footnote).foregroundStyle(Ink.onAccent)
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
                        Text("Share idea").font(.subheadline.bold()).foregroundStyle(Ink.link).frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
            }
        }
        .onAppear {
            guard !opened else { return }
            opened = true
            idea = initialIdea ?? library.mine.drafts[key] ?? ""
            confirming = initialIdea?.trimmed.isEmpty == false
            result = initialIdea == nil ? (library.mine.drafts[key + ".result"] ?? "") : ""
        }
        .task(id: request) {
            guard let current = request, let owner = library.actorID else { return }
            defer { if request == current { request = nil } }
            let prompt = idea.trimmed
            guard !prompt.isEmpty, library.mine.balance >= CreatorTopic.suggestionCost else {
                feedback = "You need \(CreatorTopic.suggestionCost) coins for a suggestion."
                return
            }
            if let warning = CommunityText.objection(in: prompt) { feedback = warning; return }
            do {
                let text = try await CloudWorkshop.generate(topic: topic, idea: prompt).trimmed
                guard !Task.isCancelled, request == current, library.actorID == owner else { return }
                guard !text.isEmpty else { throw StudioIssue("No suggestion came back. Try again with another detail.") }
                guard CommunityText.objection(in: text) == nil else {
                    feedback = "This suggestion couldn’t be shown. No coins were spent."
                    return
                }
                let entryID = "workshop-" + current.uuidString
                guard library.edit({ book in
                    guard !book.coins.contains(where: { $0.id == entryID }) else { return }
                    guard book.balance >= CreatorTopic.suggestionCost else {
                        throw StudioIssue("Your balance changed. No coins were spent.")
                    }
                    book.coins.append(CoinEntry(id: entryID, delta: -CreatorTopic.suggestionCost,
                                                reason: "AI suggestion · " + topic.toolName))
                    if book.workshopSuggestions == nil { book.workshopSuggestions = [] }
                    book.workshopSuggestions?.append(WorkshopAnswer(id: current, workshopTopic: topic.rawValue, creatorPrompt: prompt, suggestedCopy: text))
                }) else { feedback = "Couldn’t complete this request. No coins were spent."; return }
                result = text
                feedback = "Saved in Saved ideas · \(CreatorTopic.suggestionCost) coins spent."
            } catch {
                guard !Task.isCancelled, request == current, library.actorID == owner else { return }
                feedback = (error as? StudioIssue)?.message ?? "Couldn’t reach the workshop. Your idea is still here."
            }
        }
        .task(id: guideAttempt) {
            guideFailed = false
            do { let value = try await CloudWorkshop.guide(for: topic); try Task.checkCancellation(); guide = value }
            catch { if !Task.isCancelled { guideFailed = true } }
        }
        .onDisappear { request = nil; confirming = false }
    }

    @ViewBuilder private var generationControls: some View {
        let cost = CreatorTopic.suggestionCost
        if request != nil {
            ResourceActivity("Writing your suggestion…")
            ActionLink("Cancel request") {
                request = nil
                feedback = "Request cancelled. No coins were spent."
            }
        } else if library.mine.balance < cost {
            Text("A suggestion costs \(cost) coins. You need more coins to generate one.").hint()
            ActionLink("Open wallet") { nav.push(.wallet) }
        } else if confirming {
            VStack(alignment: .leading, spacing: 10) {
                Text("Send this idea to Groq?").font(.headline)
                Text("Supabase sends the idea above and the selected task to Groq to generate a suggestion. Supabase also receives a random daily identifier to limit requests. Leave out private details.").hint()
                Text("A successful suggestion is saved to your account’s Saved ideas for \(cost) coins. Failed or cancelled requests cost 0 coins.").hint()
                Button("Send to Groq · \(cost) coins") {
                    guard request == nil, !idea.trimmed.isEmpty, library.mine.balance >= cost else { return }
                    confirming = false; feedback = nil; request = UUID()
                }.buttonStyle(ConsoleButton())
                FlowChoices {
                    ActionLink("Continue editing") { confirming = false }
                    ActionLink("Privacy policy") { nav.push(.policy(.privacy)) }
                }
            }.padding(14).paperCard(radius: 14)
        } else {
            Button("Review AI request · \(cost) coins") { confirming = true }
                .buttonStyle(ConsoleButton()).disabled(idea.trimmed.isEmpty)
        }
    }
}

struct SavedTopicIdeas: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var expanded: UUID?
    @State private var deleting: UUID?
    var body: some View {
        let suggestions = library.mine.workshopSuggestions ?? []
        let topics = CreatorTopic.allCases.filter { library.mine.drafts["topic." + $0.rawValue] != nil }
        Page("Topic ideas") {
            if topics.isEmpty {
                EmptyMessage(title: "No saved ideas yet", detail: "Start with a clip, then save your caption here.")
                Button("Write a caption") { nav.push(.topic(.captions)) }.buttonStyle(ConsoleButton())
            }
            if !suggestions.isEmpty {
                SectionName("AI suggestions")
                ForEach(suggestions.reversed()) { suggestion in
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            deleting = nil
                            expanded = expanded == suggestion.id ? nil : suggestion.id
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(CreatorTopic(rawValue: suggestion.workshopTopic)?.toolName ?? "Suggestion")
                                    .font(.caption.weight(.semibold)).foregroundStyle(Ink.link)
                                Text(suggestion.creatorPrompt).font(.headline).multilineTextAlignment(.leading)
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(PaperPress()).accessibilityValue(expanded == suggestion.id ? "Expanded" : "Collapsed")
                        if expanded == suggestion.id {
                            Text(suggestion.suggestedCopy).textSelection(.enabled)
                            if deleting == suggestion.id {
                                Text("Delete this saved answer and its prompt? The charge stays in Transactions.").hint()
                                FlowChoices {
                                    ActionLink("Delete suggestion") {
                                        if library.edit({ $0.workshopSuggestions?.removeAll { $0.id == suggestion.id } }) {
                                            deleting = nil; expanded = nil
                                        }
                                    }
                                    ActionLink("Keep suggestion") { deleting = nil }
                                }
                            } else {
                                ActionLink("Remove from saved ideas") { deleting = suggestion.id }
                            }
                        }
                    }
                    Divider().overlay(Ink.rule)
                }
            }
            if !topics.isEmpty { SectionName("Your drafts") }
            ForEach(topics) { topic in
                RowAction(title: topic.title) { nav.push(.topic(topic)) }
                Text(library.mine.drafts["topic." + topic.rawValue] ?? "").hint()
            }
        }
    }
}
