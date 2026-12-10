import SwiftUI

enum Ink {
    static let ground = Color("BoothInk")
    static let panel = Color(red: 0.145, green: 0.128, blue: 0.151)
    static let paper = Color(red: 0.965, green: 0.950, blue: 0.930)
    static let subtle = Color(red: 0.755, green: 0.727, blue: 0.738)
    static let apricot = Color(red: 0.965, green: 0.722, blue: 0.576)
    static let rule = Color.white.opacity(0.13)
    static func title(_ size: CGFloat = 36) -> Font { .custom("DMSerifText-Italic", size: size, relativeTo: .largeTitle) }
}

extension Text {
    func hint() -> some View { font(.subheadline).foregroundStyle(Ink.subtle).fixedSize(horizontal: false, vertical: true) }
}

struct ConsoleButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).multilineTextAlignment(.center)
            .padding(.horizontal, 19).frame(minHeight: 46)
            .foregroundStyle(filled ? Ink.ground : Ink.paper)
            .background(filled ? Ink.apricot : Ink.panel, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct ActionLink: View {
    let text: String
    let action: () -> Void
    init(_ text: String, action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.apricot)
                .frame(minWidth: 44, minHeight: 44).padding(.horizontal, 3).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct Glyph: View {
    let name: String
    var size: CGFloat = 21
    var body: some View {
        Image("Dial-" + name).renderingMode(.template).resizable().scaledToFit()
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct GlyphButton: View {
    let name: String
    let label: String
    var selected = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Glyph(name: name).foregroundStyle(selected ? Ink.apricot : Ink.paper)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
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
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button {
                        choice = option
                    } label: {
                        Text(option).font(.subheadline.weight(choice == option ? .bold : .regular))
                            .foregroundStyle(choice == option ? Ink.ground : Ink.subtle)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(choice == option ? Ink.paper : Ink.panel, in: Capsule())
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(choice == option ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden)
    }
}

struct Page<Actions: View, Content: View>: View {
    let title: String
    let back: Bool
    let backAction: (() -> Void)?
    let actions: Actions
    let content: Content
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var lineup: LineupDesk
    @State private var artworkFailed = false

    init(_ title: String, back: Bool = true, backAction: (() -> Void)? = nil, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        self.title = title; self.back = back; self.backAction = backAction; self.actions = actions(); self.content = content()
    }

    private func goBack() {
        if let backAction { backAction() } else { dismiss() }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        if back { GlyphButton(name: "back", label: "Back", action: goBack) }
                        Text(title).font(Ink.title()).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 6)
                        actions
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if back { GlyphButton(name: "back", label: "Back", action: goBack) }
                            Spacer(); actions
                        }
                        Text(title).font(Ink.title())
                    }
                }
                if artworkFailed { ActionLink("Retry unavailable images") { lineup.refresh() } }
                content
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(.vertical, 12).padding(.bottom, 12)
            .pageMargins().frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onPreferenceChange(ArtworkReadFailure.self) { artworkFailed = $0 }
        .foregroundStyle(Ink.paper).background(Ink.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension Page where Actions == EmptyView {
    init(_ title: String, back: Bool = true, backAction: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, back: back, backAction: backAction, actions: { EmptyView() }, content: content)
    }
}

struct RowAction: View {
    let title: String
    var detail: String = ""
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(title).font(.body.weight(.medium))
                Spacer(minLength: 6)
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(Ink.subtle).multilineTextAlignment(.trailing) }
                Glyph(name: "back", size: 12).rotationEffect(.degrees(180)).foregroundStyle(Ink.subtle)
            }.padding(.vertical, 6).frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
        Divider().overlay(Ink.rule)
    }
}

struct FieldSurface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 13).padding(.vertical, 12).frame(minHeight: 46)
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 9)).tint(Ink.apricot)
    }
}
extension View {
    func entryStyle() -> some View { modifier(FieldSurface()) }
    @ViewBuilder func pageMargins() -> some View {
        #if LULU_DUO_SDK
        if #available(iOS 27.1, *) { self.padding(.horizontal, 8).contentMargins(for: .container, edges: .horizontal) }
        else { self.padding(.horizontal, 20) }
        #else
        self.padding(.horizontal, 20)
        #endif
    }
}

struct EmptyMessage: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(detail).hint()
        }.padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionName: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader) }
}
