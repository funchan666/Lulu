import SwiftUI

enum Ink {
    static let violet = Color(red: 0.48, green: 0.19, blue: 0.86)
    static let mediaShade = Color(red: 0.045, green: 0.060, blue: 0.13)
    static let link = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.82, green: 0.75, blue: 0.98, alpha: 1)
            : UIColor(red: 0.30, green: 0.24, blue: 0.60, alpha: 1)
    })
    static let ground = Color("BoothInk")
    static let panel = Color("LuluPanel")
    static let text = Color("LuluText")
    static let subtle = Color("LuluSecondary")
    static let accent = Color("LuluAccent")
    static let onAccent = Color("LuluOnAccent")
    static let selected = Color("LuluSelected")
    static let cobalt = Color(red: 0.21, green: 0.33, blue: 0.79)
    static let lilac = Color(red: 0.80, green: 0.73, blue: 0.97)
    static let coral = Color(red: 1, green: 0.56, blue: 0.51)
    static let rule = Color("LuluDivider")
    static let reading = Font.custom("Barlow-Regular", size: 17, relativeTo: .body)
    static let supporting = Font.custom("Barlow-Regular", size: 16, relativeTo: .subheadline)
    static let compactAction = Font.custom("BarlowSemiCondensed-SemiBold", size: 16, relativeTo: .subheadline)
    static let actionLabel = Font.custom("BarlowSemiCondensed-SemiBold", size: 18, relativeTo: .headline)
    static let sectionHeading = Font.custom("BarlowSemiCondensed-SemiBold", size: 23, relativeTo: .title3)
    static func title(_ size: CGFloat = 36) -> Font { .custom("DMSerifText-Italic", size: size, relativeTo: .largeTitle) }
}

extension Text {
    func hint() -> some View { font(Ink.supporting).foregroundStyle(Ink.subtle).fixedSize(horizontal: false, vertical: true) }
}

/// Shared touch feedback for cards and controls that supply their own artwork.
struct PaperPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.84 : 1) : 0.52)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ConsoleButton: ButtonStyle {
    var filled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        let shape = Capsule()
        return configuration.label
            .font(Ink.actionLabel).multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 9).frame(minWidth: 44, minHeight: 46)
            .foregroundStyle(filled ? Color.white : Ink.link)
            .background {
                shape.fill(filled ? Ink.violet : Ink.panel)
            }
            .overlay { shape.strokeBorder(filled ? Color.white.opacity(0.16) : Ink.rule, lineWidth: 0.75).allowsHitTesting(false) }
            .contentShape(shape)
            .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
            .opacity(enabled ? (pressed ? 0.88 : 1) : 0.52)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: pressed)
    }
}

struct CreateAction: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Glyph(name: "plus", size: 15)
                Text(title).font(Ink.compactAction)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(Ink.violet.gradient, in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.21), lineWidth: 0.75).allowsHitTesting(false) }
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }
}

struct FollowButton: View {
    let isFollowing: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if !isFollowing { Glyph(name: "plus", size: 12) }
                Text(isFollowing ? "Following" : "Follow").font(Ink.compactAction)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(isFollowing ? Ink.link : Color.white)
            .background(isFollowing ? Ink.panel : Ink.violet, in: Capsule())
            .overlay { Capsule().strokeBorder(isFollowing ? Ink.rule : .clear).allowsHitTesting(false) }
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
            .accessibilityAddTraits(isFollowing ? .isSelected : [])
    }
}

struct ActionLink: View {
    let text: String
    let icon: PaperGlyph?
    let action: () -> Void
    init(_ text: String, icon: PaperGlyph? = nil, action: @escaping () -> Void) {
        self.text = text
        self.icon = icon
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Glyph(name: icon.rawValue, size: 16) }
                Text(text).font(Ink.compactAction).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(Ink.link)
            .background(Ink.panel, in: Capsule())
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

}

enum PaperGlyph: String {
    case feed, mic, topics, messages, member, search, plus, heart, save, play, back, share
}

struct Glyph: View {
    let name: String
    var size: CGFloat = 21
    var body: some View {
        Group {
            if let mark = PaperGlyph(rawValue: name) {
                StudioArt(name: mark.rawValue, collection: .controls, fit: true)
            } else {
                StudioArt(name: "Dial-" + name, template: true, fit: true)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct GlyphButton: View {
    let name: String
    let label: String
    var selected = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Glyph(name: name, size: 24).foregroundStyle(Ink.text)
                .saturation(name == "heart" && !selected ? 0 : 1)
                .frame(width: 38, height: 38)
                .background(selected ? Ink.selected : Ink.ground, in: Circle())
                .overlay { if selected { Circle().strokeBorder(Ink.link, lineWidth: 1).allowsHitTesting(false) } }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityLabel(label)
    }
}

struct FlowChoices: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat = 2

    private func arrange(_ children: Subviews, width: CGFloat) -> ([CGPoint], CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in children {
            let size = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0 && x + size.width > width { x = 0; y += line + lineSpacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            line = max(line, size.height)
        }
        return (points, CGSize(width: min(width, widest), height: y + line))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).1
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let positions = arrange(subviews, width: bounds.width).0
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + positions[index].x, y: bounds.minY + positions[index].y),
                       anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

struct ChoiceStrip: View {
    let options: [String]
    @Binding var choice: String
    var pills = false
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button {
                        choice = option
                    } label: {
                        Text(option).font(choice == option ? Ink.compactAction : Ink.supporting)
                            .foregroundStyle(choice == option ? (pills ? Color.white : Ink.link) : Ink.subtle)
                            .padding(.horizontal, pills ? 12 : 4)
                            .padding(.vertical, pills ? 6 : 0)
                            .background {
                                if pills { Capsule().fill(choice == option ? Ink.violet : Ink.panel) }
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .overlay(alignment: .bottom) {
                                if !pills && choice == option { Capsule().fill(Ink.link).frame(width: 20, height: 2) }
                            }
                            .contentShape(Rectangle())
                    }.buttonStyle(PaperPress()).accessibilityAddTraits(choice == option ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden)
    }
}

private struct DetailReturnKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var detailReturn: (() -> Void)? {
        get { self[DetailReturnKey.self] }
        set { self[DetailReturnKey.self] = newValue }
    }
}

extension View {
    func paperCard(fill: Color = Ink.panel, radius: CGFloat = 18, edge: Color = Ink.rule) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill).clipShape(shape)
            .overlay { shape.strokeBorder(edge, lineWidth: 1).allowsHitTesting(false) }
    }

    func studioViewport(hideStatus: Bool = true) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Ink.ground.ignoresSafeArea(.container) }
            .modifier(StudioNoticesInset())
            .statusBarHidden(hideStatus)
    }

    func studioSheet<Item: Identifiable, Panel: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Panel) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in content(item).environment(\.detailReturn, nil).studioViewport() }
    }

    func studioSheet<Panel: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Panel) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { content().environment(\.detailReturn, nil).studioViewport() }
    }

    func studioFullScreenCover<Panel: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Panel) -> some View {
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) { content().environment(\.detailReturn, nil).studioViewport() }
    }
}

struct TabBackdrop: View {
    var detail = false

    var body: some View {
        GeometryReader { proxy in
            Ink.ground.overlay {
                Image("NightWash").resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                    .clipped().opacity(detail ? 0.38 : 1)
            }
        }
        .ignoresSafeArea(.container)
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct TabHeading<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Ink.title(25))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            actions()
        }.frame(minHeight: 44).foregroundStyle(.white)
    }
}

struct TabSearchField: View {
    let prompt: String
    @Binding var query: String

    var body: some View {
        HStack {
            TextField(prompt, text: $query).font(Ink.supporting).submitLabel(.search)
            Glyph(name: "search", size: 16)
        }.padding(.horizontal, 14).frame(minHeight: 44)
            .background(Ink.mediaShade.opacity(0.76), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1).allowsHitTesting(false) }
    }
}

struct Page<Actions: View, Content: View>: View {
    let title: String
    let back: Bool
    let backAction: (() -> Void)?
    let actions: Actions
    let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.detailReturn) private var detailReturn
    @EnvironmentObject private var lineup: LineupDesk
    @State private var artworkFailed = false

    init(_ title: String, back: Bool = true, backAction: (() -> Void)? = nil, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        self.title = title; self.back = back; self.backAction = backAction; self.actions = actions(); self.content = content()
    }

    private func goBack() {
        if let action = backAction ?? detailReturn { action() } else { dismiss() }
    }

    var body: some View {
        VStack(spacing: 0) {
            if back || Actions.self != EmptyView.self {
                HStack(spacing: 8) {
                    if back { GlyphButton(name: "back", label: "Back", action: goBack) }
                    if back && Actions.self == EmptyView.self {
                        Text(title).font(Ink.actionLabel)
                            .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: .infinity)
                        Color.clear.frame(width: 44, height: 1).accessibilityHidden(true)
                    } else {
                        Spacer(minLength: 0)
                        actions
                    }
                }
                .frame(maxWidth: 780).pageMargins()
                .padding(.vertical, 3)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if artworkFailed { ActionLink("Retry unavailable images") { lineup.retryArtwork() } }
                    content
                }
                .frame(maxWidth: 780, alignment: .leading)
                .padding(.top, back || Actions.self != EmptyView.self ? 6 : 8)
                .padding(.bottom, 22)
                .pageMargins(compact: !back).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .clipped()
        }
        .accessibilityIdentifier("screen." + title)
        .onPreferenceChange(ArtworkReadFailure.self) { artworkFailed = $0 }
        .foregroundStyle(Ink.text).background { TabBackdrop(detail: back) }
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension Page where Actions == EmptyView {
    init(_ title: String, back: Bool = true, backAction: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, back: back, backAction: backAction, actions: { EmptyView() }, content: content)
    }
}

struct LoadingTrack: View {
    var tint = Ink.link
    var track = Ink.rule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        track.frame(width: 52, height: 3)
            .overlay(alignment: .leading) {
                let segment = tint.frame(width: 18, height: 3)
                if reduceMotion {
                    segment
                } else {
                    segment.phaseAnimator([false, true]) { line, atEnd in
                        line.offset(x: atEnd ? 34 : 0)
                    } animation: { _ in .easeInOut(duration: 0.65) }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }
}

struct ResourceActivity: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 12) {
            LoadingTrack()
            Text(title).font(Ink.supporting).foregroundStyle(Ink.subtle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct RowAction: View {
    let title: String
    var detail: String = ""
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(title).font(Ink.reading)
                Spacer(minLength: 6)
                if !detail.isEmpty { Text(detail).font(Ink.supporting).foregroundStyle(Ink.subtle).multilineTextAlignment(.trailing) }
                Glyph(name: "back", size: 12).rotationEffect(.degrees(180)).foregroundStyle(Ink.subtle)
            }.padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 48)
                .paperCard(radius: 12, edge: .clear)
                .contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }
}

struct FieldSurface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 13).padding(.vertical, 12).frame(minHeight: 46)
            .paperCard(radius: 13).tint(Ink.accent)
    }
}
extension View {
    func entryStyle() -> some View { modifier(FieldSurface()) }
    @ViewBuilder func pageMargins(compact: Bool = false) -> some View {
        #if LULU_DUO_SDK
        if #available(iOS 27.1, *) { self.padding(.horizontal, compact ? 0 : 8).contentMargins(for: .container, edges: .horizontal) }
        else { self.padding(.horizontal, compact ? 14 : 20) }
        #else
        self.padding(.horizontal, compact ? 14 : 20)
        #endif
    }
}

struct EmptyMessage: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Ink.actionLabel)
            Text(detail).hint()
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).paperCard()
    }
}

struct SectionName: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(Ink.sectionHeading).accessibilityAddTraits(.isHeader) }
}
