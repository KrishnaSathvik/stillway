import StillwayKit
import SwiftUI
import UIKit

/// White, near-black, greys. Orange is what will change, blue is where you are, green is finished.
extension Color {
    private static func two(_ l: UInt32, _ d: UInt32) -> Color {
        func c(_ h: UInt32) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c(d) : c(l) })
    }
    static let paper = two(0xFFFFFF, 0x0E0F10)
    /// Sheets lie on top, so in the dark they're a little lighter.
    static let sheet = two(0xFFFFFF, 0x191A1D)
    static let ink = two(0x0E0F10, 0xF5F5F4)
    /// Second line: quieter, still easy to read.
    static let quiet = two(0x63676B, 0xADB1B5)
    /// The grey half of a headline.
    static let faint = two(0x8A8E92, 0x979BA0)
    static let line = two(0xDFE1E3, 0x2C2E31)
    static let wash = two(0xF4F4F4, 0x26282C)
    static let change = two(0xE9590F, 0xFF7A38)
    static let here = two(0x2B6DF3, 0x6496FF)
    static let done = two(0x17834A, 0x41C27F)
}

extension Font {
    private static func text(_ w: String, _ s: CGFloat, _ r: Font.TextStyle) -> Font { .custom("StillwayText-\(w)", size: s, relativeTo: r) }
    static let huge = text("Light", 33, .largeTitle)
    static let big = text("Light", 30, .title)
    static let title = text("Light", 23, .title2)
    static let lead = text("Regular", 18, .title3)
    static let body2 = text("Regular", 16, .body)
    static let strong = text("Medium", 16, .body)
    static let small = text("Regular", 14, .subheadline)
    static let smallStrong = text("Medium", 14, .subheadline)
    static let tiny = text("Regular", 13, .footnote)
    static let brand = text("Semi", 18, .headline)
    static let press = text("Medium", 16.5, .body)
}

extension View {
    func huge() -> some View { font(.huge).tracking(-1.1).lineSpacing(-2) }
    func big() -> some View { font(.big).tracking(-0.95).lineSpacing(-1) }
    func titled() -> some View { font(.title).tracking(-0.6) }
    /// Side margins, the same on every screen.
    func sides() -> some View { padding(.horizontal, 20) }
    func hair(_ edge: Alignment = .bottom) -> some View { overlay(alignment: edge) { Rectangle().fill(Color.line).frame(height: 1 / UIScreen.main.scale * 1.5) } }
    /// Fades and slides, unless the person asked for less movement.
    func calm<V: Equatable>(_ a: Animation = .smooth(duration: 0.35), value: V) -> some View { modifier(Calm(a: a, value: value)) }
}
struct Calm<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    let a: Animation, value: V
    func body(content: Content) -> some View { content.animation(still ? .linear(duration: 0.12) : a, value: value) }
}

/// Two lines: what it is, then what follows from it.
struct Headline: View {
    let one: String; var two: String? = nil; var size: Font = .huge
    var body: some View {
        (Text(one).foregroundStyle(Color.ink) + Text(two.map { "\n" + $0 } ?? "").foregroundStyle(Color.faint))
            .modifier(Sized(size: size)).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
    struct Sized: ViewModifier { let size: Font; func body(content: Content) -> some View { if size == .huge { content.huge() } else if size == .big { content.big() } else { content.titled() } } }
}

/// The mark: a small light and its three rays.
struct Mark: View {
    var size: CGFloat = 22
    var body: some View {
        Canvas { c, s in
            let k = s.width / 22; c.scaleBy(x: k, y: k)
            c.fill(Path(ellipseIn: CGRect(x: 0.6, y: 7.6, width: 6.8, height: 6.8)), with: .color(.ink))
            var p = Path(); p.move(to: .init(x: 9, y: 11)); p.addLine(to: .init(x: 20, y: 11)); p.move(to: .init(x: 8.6, y: 9.4)); p.addLine(to: .init(x: 19, y: 4.2)); p.move(to: .init(x: 8.6, y: 12.6)); p.addLine(to: .init(x: 19, y: 17.8))
            c.stroke(p, with: .color(.ink), style: .init(lineWidth: 1.5, lineCap: .round))
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

// MARK: Buttons

/// The lamp. One on a screen, never two.
struct Lamp: ButtonStyle {
    var wide = false, tight = false
    @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.press).tracking(-0.2).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, tight ? 14 : 24).frame(minHeight: 52).frame(maxWidth: wide ? .infinity : nil)
            .foregroundStyle(on ? Color.paper : Color.quiet).background(on ? Color.ink : Color.wash, in: Capsule())
            .scaleEffect(c.isPressed ? 0.975 : 1).opacity(c.isPressed ? 0.86 : 1).animation(.snappy(duration: 0.18), value: c.isPressed)
            .contentShape(Capsule())
    }
}
/// A second choice: quieter, same shape.
struct Soft: ButtonStyle {
    var wide = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.strong).tracking(-0.2).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 18).frame(minHeight: 44).frame(maxWidth: wide ? .infinity : nil)
            .foregroundStyle(Color.ink).background(Color.wash, in: Capsule()).opacity(c.isPressed ? 0.6 : 1).contentShape(Capsule())
    }
}
/// Another way to begin, as big as the lamp but without its light.
struct Ring: ButtonStyle {
    var wide = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.press).tracking(-0.2).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 16).frame(minHeight: 52).frame(maxWidth: wide ? .infinity : nil)
            .foregroundStyle(Color.ink).background(Color.paper, in: Capsule()).overlay(Capsule().strokeBorder(Color.faint.opacity(0.7), lineWidth: 1)).opacity(c.isPressed ? 0.6 : 1).contentShape(Capsule())
    }
}
/// Words you can press.
struct Words: ButtonStyle {
    var color: Color = .ink
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.body2).tracking(-0.2).foregroundStyle(color).frame(minHeight: 44).contentShape(Rectangle()).opacity(c.isPressed ? 0.5 : 1) }
}
struct Bare: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.contentShape(Rectangle()).opacity(c.isPressed ? 0.6 : 1) } }

struct Icon: View {
    let name: String; var size: CGFloat = 19; var weight: Font.Weight = .light
    init(_ name: String, _ size: CGFloat = 19, _ weight: Font.Weight = .regular) { self.name = name; self.size = size; self.weight = weight }
    var body: some View { Image(systemName: name).font(.system(size: size, weight: weight)).accessibilityHidden(true) }
}

// MARK: Pages

/// Every screen but the first: a way back, a name, and room for one button at the bottom.
struct Page<Content: View, Trail: View, Foot: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var back: (() -> Void)?
    @ViewBuilder var content: Content
    @ViewBuilder var trail: Trail
    @ViewBuilder var foot: Foot
    init(_ title: String, back: (() -> Void)? = nil, @ViewBuilder content: () -> Content, @ViewBuilder trail: () -> Trail = { EmptyView() }, @ViewBuilder foot: () -> Foot = { EmptyView() }) {
        self.title = title; self.back = back; self.content = content(); self.trail = trail(); self.foot = foot()
    }
    var body: some View {
        ScrollViewReader { r in
            ScrollView { VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 28).id("top") }
                .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
                .environment(\.reveal) { id in withAnimation(.smooth(duration: 0.35)) { r.scrollTo(id, anchor: id == "top" ? .top : .bottom) } }
        }
            .safeAreaInset(edge: .top, spacing: 0) { Top(title: title, back: back ?? { dismiss() }) { trail } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if Foot.self != EmptyView.self { foot.sides().padding(.top, 10).padding(.bottom, 10).frame(maxWidth: .infinity).background { VStack(spacing: 0) { LinearGradient(colors: [.paper.opacity(0), .paper], startPoint: .top, endPoint: .bottom).frame(height: 26); Color.paper }.padding(.top, -26).ignoresSafeArea(edges: .bottom) } } }
            .background(Color.paper).toolbar(.hidden, for: .navigationBar)
    }
}

struct Top<Trail: View>: View {
    let title: String; let back: (() -> Void)?; @ViewBuilder var trail: Trail
    var body: some View {
        HStack(spacing: 2) {
            if let back { Button(action: back) { Icon("arrow.left", 19).frame(width: 44, height: 44) }.buttonStyle(Bare()).padding(.leading, -13).accessibilityLabel("Back").accessibilityIdentifier("back") }
            Text(title).font(.strong).tracking(-0.2).lineLimit(1)
            Spacer(minLength: 12)
            trail
        }.foregroundStyle(Color.ink).frame(height: 52).sides().background(Color.paper.opacity(0.97))
    }
}

/// A sheet with a headline, a few choices and one button.
struct Sheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String; var second: String?
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 320
    init(_ title: String, _ second: String? = nil, @ViewBuilder content: () -> Content) { self.title = title; self.second = second; self.content = content() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Headline(one: title, two: second, size: .title)
                    Button { dismiss() } label: { Icon("xmark", 15).foregroundStyle(Color.quiet).frame(width: 44, height: 44) }.buttonStyle(Bare()).padding(.top, -9).padding(.trailing, -14).accessibilityLabel("Close").accessibilityIdentifier("close")
                }.padding(.top, 26).padding(.bottom, 14)
                content
            }.sides().padding(.bottom, 14).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }.scrollBounceBehavior(.basedOnSize).background(Color.sheet).presentationDetents([.height(min(height + 20, 760))]).presentationCornerRadius(28).presentationBackground(Color.sheet).presentationDragIndicator(.hidden)
    }
}

/// Where you are on the way to a film. Green is finished, blue is now.
struct Steps: View {
    @Environment(\.reveal) private var reveal
    let all: [Step], now: Step; var done: (Step) -> Bool = { _ in false }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(all.enumerated()), id: \.element) { i, s in
                let on = s == now, ok = done(s) && !on
                VStack(alignment: .leading, spacing: 7) {
                    Capsule().fill(on ? Color.here : ok ? Color.done : Color.line).frame(height: 3)
                    HStack(spacing: 5) { if ok { Icon("checkmark", 10, .semibold).foregroundStyle(Color.done) } else { Text("\(i + 1)").monospacedDigit() }; Text(s.name) }.font(on ? .smallStrong : .small).foregroundStyle(on ? Color.ink : Color.quiet).lineLimit(1).minimumScaleFactor(0.7)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(.top, 8).accessibilityElement(children: .ignore).accessibilityLabel("Step \((all.firstIndex(of: now) ?? 0) + 1) of \(all.count), \(now.name)").accessibilityIdentifier("steps-\(now.rawValue)")
            // The next step begins at the top of the page.
            .onChange(of: now) { reveal("top") }
    }
}
/// A choice that needs a sentence: what it is, and what it means for you.
struct Way: View {
    let title: String, about: String, icon: String, act: () -> Void
    init(_ t: String, _ a: String, _ i: String, act: @escaping () -> Void) { title = t; about = a; icon = i; self.act = act }
    var body: some View {
        Button(action: act) {
            HStack(spacing: 16) {
                Icon(icon, 19, .light).frame(width: 46, height: 46).overlay(Circle().strokeBorder(Color.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.strong); Text(about).font(.small).foregroundStyle(Color.quiet).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 4); Icon("chevron.right", 12, .medium).foregroundStyle(Color.faint)
            }.foregroundStyle(Color.ink).padding(.vertical, 14).hair().contentShape(Rectangle())
        }.buttonStyle(Bare())
    }
}
extension EnvironmentValues { @Entry var reveal: @MainActor (String) -> Void = { _ in } }
/// A row that opens what fewer people need, right where it is.
struct More<Content: View>: View {
    @Environment(\.reveal) private var reveal
    let title: String, detail: String; @Binding var open: Bool; let content: Content
    init(title: String, detail: String, open: Binding<Bool>, @ViewBuilder content: () -> Content) { self.title = title; self.detail = detail; _open = open; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.28)) { open.toggle() } } label: {
                HStack(spacing: 12) {
                    Text(title).font(.body2).tracking(-0.2).foregroundStyle(Color.ink).layoutPriority(1); Spacer(minLength: 8)
                    if !open { Text(detail).font(.body2).tracking(-0.2).foregroundStyle(Color.quiet).lineLimit(1) }
                    Icon("chevron.down", 12, .medium).foregroundStyle(Color.faint).rotationEffect(.degrees(open ? 180 : 0))
                }.frame(minHeight: 56).hair().contentShape(Rectangle())
            }.buttonStyle(Bare()).accessibilityValue(open ? "Open" : detail).accessibilityIdentifier("more-choices")
            if open { VStack(alignment: .leading, spacing: 0) { content }.padding(.leading, 16).transition(.opacity) }
        }.id("more").onChange(of: open) { if $1 { Task { try? await Task.sleep(for: .seconds(0.3)); reveal("more") } } }
    }
}
extension View {
    /// Fades out at the right edge, so it's clear there is more to the side.
    func goesOn() -> some View { mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 44) } } }
}

// MARK: Rows

/// Name on the left, what it is now on the right. A hairline below.
struct Row<Trail: View>: View {
    let title: String; var detail: String?; var go = true; let act: (() -> Void)?
    @ViewBuilder var trail: Trail
    init(_ title: String, _ detail: String? = nil, go: Bool = true, act: (() -> Void)? = nil, @ViewBuilder trail: () -> Trail = { EmptyView() }) { self.title = title; self.detail = detail; self.go = go; self.act = act; self.trail = trail() }
    var body: some View {
        let row = HStack(spacing: 12) {
            Text(title).font(.body2).tracking(-0.2).foregroundStyle(Color.ink).layoutPriority(1)
            Spacer(minLength: 8)
            if let detail { Text(detail).font(.body2).tracking(-0.2).foregroundStyle(Color.quiet).lineLimit(1).truncationMode(.tail) }
            trail
            if act != nil, go { Icon("chevron.right", 12, .medium).foregroundStyle(Color.faint) }
        }.frame(minHeight: 56).hair().contentShape(Rectangle())
        if let act { Button(action: act) { row }.buttonStyle(Bare()) } else { row }
    }
}

/// One of several. The blue dot says which one is on.
struct Pick: View {
    let title: String; var about: String?; let on: Bool; let act: () -> Void
    init(_ title: String, _ about: String? = nil, on: Bool, act: @escaping () -> Void) { self.title = title; self.about = about; self.on = on; self.act = act }
    var body: some View {
        Button(action: { act(); UISelectionFeedbackGenerator().selectionChanged() }) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(on ? .strong : .body2).tracking(-0.2).foregroundStyle(Color.ink)
                    if let about { Text(about).font(.small).foregroundStyle(Color.quiet).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 8)
                Dot(.here).opacity(on ? 1 : 0)
            }.padding(.vertical, 11).frame(minHeight: 54).hair().contentShape(Rectangle())
        }.buttonStyle(Bare()).accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

struct Dot: View { let color: Color; var size: CGFloat = 7; init(_ c: Color, _ s: CGFloat = 7) { color = c; size = s }; var body: some View { Circle().fill(color).frame(width: size, height: size).accessibilityHidden(true) } }

struct Switch: View {
    let title: String; var about: String?; @Binding var on: Bool
    init(_ title: String, _ about: String? = nil, on: Binding<Bool>) { self.title = title; self.about = about; _on = on }
    var body: some View {
        Toggle(isOn: $on) { VStack(alignment: .leading, spacing: 2) { Text(title).font(.body2).tracking(-0.2).foregroundStyle(Color.ink); if let about { Text(about).font(.small).foregroundStyle(Color.quiet) } } }
            .toggleStyle(Slim()).padding(.vertical, 11).frame(minHeight: 56).hair()
    }
    struct Slim: ToggleStyle {
        func makeBody(configuration c: Configuration) -> some View {
            Button { c.isOn.toggle(); UISelectionFeedbackGenerator().selectionChanged() } label: {
                HStack { c.label.multilineTextAlignment(.leading); Spacer(minLength: 12)
                    Capsule().fill(c.isOn ? Color.ink : Color.clear).overlay(Capsule().strokeBorder(c.isOn ? Color.ink : Color.faint, lineWidth: 1.2)).frame(width: 46, height: 28)
                        .overlay(alignment: c.isOn ? .trailing : .leading) { Circle().fill(c.isOn ? Color.paper : Color.faint).frame(width: 18, height: 18).padding(.horizontal, 5) }
                        .animation(.snappy(duration: 0.2), value: c.isOn)
                }.contentShape(Rectangle())
            }.buttonStyle(Bare()).accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } }
        }
    }
}

/// A ruler you drag. Fine lines and one bold one: where it is now.
struct Ruler: View {
    @Binding var value: Double
    let range: ClosedRange<Double>; var step = 0.5; var ends: (String, String)?; var name = "Amount"; var say: (Double) -> String = { String(format: "%.1f", $0) }
    var done: () -> Void = {}
    @State private var from: Double?
    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let w = g.size.width, n = 48, p = (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001)
                Canvas { c, s in
                    for i in 0...n {
                        let x = 1 + (s.width - 2) * CGFloat(i) / CGFloat(n), tall = i % 6 == 0, past = Double(i) / Double(n) <= p + 0.001
                        c.fill(Path(CGRect(x: x - 0.6, y: s.height / 2 - (tall ? 9 : 5), width: 1.2, height: tall ? 18 : 10)), with: .color(past ? .quiet : .line))
                    }
                    let x = 1 + (s.width - 2) * p
                    c.fill(Path(CGRect(x: x - 5, y: 0, width: 10, height: s.height)), with: .color(.paper))
                    c.fill(Path(roundedRect: CGRect(x: x - 2, y: 1, width: 4, height: s.height - 2), cornerRadius: 2), with: .color(.ink))
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { d in
                    let q = min(1, max(0, d.location.x / w)), v = range.lowerBound + q * (range.upperBound - range.lowerBound), r = (v / step).rounded() * step
                    let new = min(range.upperBound, max(range.lowerBound, r))
                    if new != value { value = new; UISelectionFeedbackGenerator().selectionChanged() }
                }.onEnded { _ in done() })
            }.frame(height: 44)
            if let ends { HStack { Text(ends.0); Spacer(); Text(ends.1) }.font(.tiny).foregroundStyle(Color.quiet) }
        }.accessibilityElement().accessibilityLabel(name).accessibilityValue(say(value)).accessibilityAdjustableAction { d in
            let big = max(step, (range.upperBound - range.lowerBound) / 20)
            value = min(range.upperBound, max(range.lowerBound, value + (d == .increment ? big : -big))); done()
        }
    }
}

/// A box to write in, the same everywhere.
struct WriteBox: View {
    @Binding var text: String; let hint: String; var lines: ClosedRange<Int> = 1...6; var font: Font = .lead
    var body: some View {
        TextField("", text: $text, prompt: Text(hint).foregroundStyle(Color.faint), axis: .vertical).font(font).tracking(-0.3).lineLimit(lines).foregroundStyle(Color.ink).tint(.change)
            .padding(.horizontal, 18).padding(.vertical, 16).background(Color.paper, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.line, lineWidth: 1))
    }
}

struct Section2: View { let t: String; init(_ t: String) { self.t = t }; var body: some View { Text(t).font(.small).foregroundStyle(Color.quiet).padding(.top, 30).padding(.bottom, 2).accessibilityAddTraits(.isHeader) } }
struct Aside: View { let t: String; init(_ t: String) { self.t = t }; var body: some View { Text(t).font(.small).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) } }

/// Nothing here yet: what this is for and the one thing to do.
struct Nothing: View {
    let one: String; let two: String; var button: String?; var act: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Headline(one: one, two: two, size: .title)
            if let button { Button(button, action: act).buttonStyle(Lamp()) }
        }.padding(.top, 36)
    }
}

/// The orange that turns to pale blue: a film that doesn't exist yet.
struct Glow: View {
    var body: some View {
        Rectangle().fill(EllipticalGradient(stops: [.init(color: Color(red: 0.917, green: 0.329, blue: 0.063), location: 0), .init(color: Color(red: 0.941, green: 0.439, blue: 0.165), location: 0.3), .init(color: Color(red: 0.976, green: 0.749, blue: 0.604), location: 0.62), .init(color: Color(red: 0.859, green: 0.902, blue: 0.961), location: 0.88), .init(color: Color(red: 0.788, green: 0.863, blue: 0.965), location: 1)], center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 1.35))
    }
}

extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    /// Swiping back keeps working although Stillway draws its own top line.
    override open func viewDidLoad() { super.viewDidLoad(); interactivePopGestureRecognizer?.delegate = self }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}
