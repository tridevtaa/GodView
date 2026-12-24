import SwiftUI
import WidgetKit

// How the home screen widgets look: one large figure each, on cream, blue or
// navy. Android draws the same (WidgetArt.kt). Sizes are for a 170 point
// tall widget and scale with it.

struct Theme {
    let back: Color
    let ink: Color
    let rule: Color

    static let cream = Theme(back: Color(rgb: 0xFBF3EC), ink: Color(rgb: 0x0A0E1A), rule: Color(rgb: 0xBFB3B2))
    static let blue = Theme(back: Color(rgb: 0x0019F5), ink: .white, rule: .white)
    static let navy = Theme(back: Color(rgb: 0x07133A), ink: .white, rule: Color(rgb: 0x8F9CC4))

    static func of(_ kind: String) -> Theme { kind == "messages" ? blue : cream }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

// Under three quarters present, attendance turns from green to amber.
private let low = 0.75
private func percent(_ share: Double?) -> String { share.map { "\(Int(($0 * 100).rounded()))%" } ?? "–" }

private enum Weight: String { case medium = "Montserrat-Medium", bold = "Montserrat-Bold" }
private func face(_ size: CGFloat, _ weight: Weight) -> Font { .custom(weight.rawValue, fixedSize: size) }

// One line of text that shrinks before it's cut short.
private struct Line: View {
    let text: String
    let size: CGFloat
    var weight = Weight.bold
    var least: CGFloat = 0.6
    init(_ text: String, _ size: CGFloat, _ weight: Weight = .bold, least: CGFloat = 0.6) {
        self.text = text
        self.size = size
        self.weight = weight
        self.least = least
    }
    var body: some View { Text(text).font(face(size, weight)).lineLimit(1).minimumScaleFactor(least) }
}

private struct Rule: View {
    let theme: Theme
    var strong = false
    var upright = false
    var body: some View {
        theme.rule.opacity(strong ? 1 : 0.7)
            .frame(width: upright ? 1 : nil, height: upright ? nil : (strong ? 1.5 : 1))
            .widgetAccentable()
    }
}

// A bell, a wallet or a calendar, drawn on a square of 24.
private struct Mark: Shape {
    let kind: String
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        switch kind {
        case "messages":
            p.move(to: at(3.5, 17.5))
            p.addQuadCurve(to: at(5.8, 10.5), control: at(5.8, 15.5))
            p.addCurve(to: at(18.2, 10.5), control1: at(5.8, 2.4), control2: at(18.2, 2.4))
            p.addQuadCurve(to: at(20.5, 17.5), control: at(18.2, 15.5))
            p.closeSubpath()
            p.move(to: at(9.6, 20.6))
            p.addQuadCurve(to: at(14.4, 20.6), control: at(12, 22.6))
            p.move(to: at(12, 4.2))
            p.addLine(to: at(12, 2.6))
        case "fees":
            p.addRoundedRect(in: CGRect(x: 2.5, y: 7.5, width: 19, height: 13.5), cornerSize: CGSize(width: 3, height: 3))
            p.move(to: at(3.4, 8))
            p.addLine(to: at(15.6, 3.3))
            p.addQuadCurve(to: at(17.8, 4.6), control: at(17.3, 2.7))
            p.addLine(to: at(18.4, 7.4))
            p.addEllipse(in: CGRect(x: 16, y: 13.4, width: 1.7, height: 1.7))
        default:
            p.addRoundedRect(in: CGRect(x: 3, y: 4.8, width: 18, height: 16.2), cornerSize: CGSize(width: 3.4, height: 3.4))
            p.move(to: at(3, 10.2))
            p.addLine(to: at(21, 10.2))
            p.move(to: at(8, 2.8))
            p.addLine(to: at(8, 6.6))
            p.move(to: at(16, 2.8))
            p.addLine(to: at(16, 6.6))
        }
        return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

private struct Icon: View {
    let kind: String
    let size: CGFloat
    var body: some View {
        Mark(kind: kind).stroke(style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round, lineJoin: .round)).frame(width: size, height: size)
    }
}

// The share present, as a thick ring with the percent in it.
private struct Ring: View {
    let share: Double?
    let size: CGFloat
    var body: some View {
        let poor = (share ?? 1) < low
        ZStack {
            Circle().stroke(Color(rgb: poor ? 0xF7DDB8 : 0xC3E5D0), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: CGFloat(share ?? 0))
                .stroke(Color(rgb: poor ? 0xD97A06 : 0x067A3B), style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            Line(percent(share), size * 0.28).padding(.horizontal, size * 0.13)
        }
        .padding(size * 0.045)
        .frame(width: size, height: size)
    }
}

// Lays a widget out for its height, in points of a 170 point one.
private struct Fit<Content: View>: View {
    let theme: Theme
    var tall = false
    @ViewBuilder let content: (CGFloat) -> Content
    var body: some View {
        GeometryReader { g in
            let u = min(g.size.width / (g.size.width > g.size.height * 1.4 ? 338 : tall ? 364 : 170), g.size.height / (tall ? 382 : 170))
            content(u)
                .padding(.horizontal, 17 * u)
                .padding(.vertical, 15 * u)
                .frame(width: g.size.width, height: g.size.height)
                .foregroundStyle(theme.ink)
        }
    }
}

// The child (or school), attendance, and the figure that matters most.
struct SummaryFace: View {
    let day: Day
    let small: Bool

    var body: some View {
        if day.signedOut {
            NoteFace(kind: "", title: "Godview", note: "Open Godview to see your day here.", theme: .navy)
        } else {
            Fit(theme: .navy) { u in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10 * u) {
                        badge((small ? 26 : 34) * u)
                        Line(day.title, (small ? 14 : 18) * u, .bold, least: 0.75)
                        if !small {
                            Spacer(minLength: 4)
                            Line(day.updated, 11.5 * u, .medium).layoutPriority(1).opacity(0.9)
                        }
                    }
                    .frame(height: (small ? 28 : 36) * u)
                    Rule(theme: .navy, strong: true).padding(.top, 10 * u)
                    if small {
                        VStack(alignment: .leading, spacing: 2 * u) {
                            attendance(26 * u, 11.5 * u, .leading)
                            if let s = day.stats.first { figure(s, 26 * u, 11.5 * u, .leading) }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    } else {
                        HStack(spacing: 12 * u) {
                            Link(destination: page("attendance")) { attendance(44 * u, 15.5 * u, .center).frame(maxWidth: .infinity) }
                            if let s = day.stats.first {
                                Rule(theme: .navy, upright: true).padding(.vertical, 5 * u)
                                Link(destination: page(s.2)) { figure(s, 44 * u, 15.5 * u, .center).frame(maxWidth: .infinity) }
                            }
                        }
                        .padding(.top, 7 * u)
                        .frame(maxHeight: .infinity)
                    }
                }
            }
        }
    }

    // Their initials, or the school's logo.
    @ViewBuilder func badge(_ size: CGFloat) -> some View {
        if let logo = day.logo {
            Image(uiImage: logo).resizable().scaledToFit().padding(size * 0.14).frame(width: size, height: size).background(.white).clipShape(Circle())
        } else {
            let letters = day.title.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined()
            Text(letters.uppercased()).font(face(size * 0.42, .bold)).foregroundStyle(Theme.navy.back)
                .frame(width: size, height: size).background(Color(rgb: 0xC3E0FC)).clipShape(Circle())
        }
    }

    func attendance(_ big: CGFloat, _ label: CGFloat, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Line(percent(day.ring), big, .bold, least: 0.5).foregroundStyle(day.ring == nil ? .white : Color(rgb: day.ring! < low ? 0xFFC56B : 0xA2FFB6)).widgetAccentable()
            Line("Attendance", label, .medium)
        }
    }

    func figure(_ s: (String, String, String), _ big: CGFloat, _ label: CGFloat, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Line(s.1, big, .bold, least: 0.5)
            Line(s.0, label, .medium)
        }
    }
}

enum CardSize { case small, medium, large }

struct CardFace: View {
    let card: Card
    let size: CardSize
    var theme: Theme { .of(card.kind) }

    var body: some View {
        if card.quiet {
            NoteFace(kind: card.signedOut ? "" : card.kind, title: card.title, note: card.note, theme: theme)
        } else if card.kind == "attendance" {
            attendance
        } else if size == .small {
            small
        } else {
            list
        }
    }

    // ----- attendance: the ring, and the days behind it
    var days: String { card.big.replacingOccurrences(of: "/", with: " of ") + (card.big.contains("/") ? " \(card.unit)" : "") }
    var name: String { card.who.isEmpty ? card.title : card.who }

    var attendance: some View {
        Fit(theme: theme) { u in
            if size == .small {
                VStack(spacing: 0) {
                    Line(name, 15.5 * u)
                    Spacer(minLength: 5 * u)
                    Ring(share: card.ring, size: 98 * u)
                    Spacer(minLength: 4 * u)
                    Line(card.ring == nil ? "Not marked yet" : days, 13.5 * u, .medium)
                }
            } else {
                HStack(spacing: 18 * u) {
                    Ring(share: card.ring, size: 132 * u)
                    VStack(alignment: .leading, spacing: 0) {
                        Line(name, 16.5 * u)
                        Line(card.ring == nil ? "Not marked yet" : days, 13 * u, .medium).padding(.top, 2 * u)
                        rows(u, 3).padding(.top, 8 * u)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // ----- small: the figure, then the newest thing (or when it's due)
    var small: some View {
        Fit(theme: theme) { u in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8 * u) {
                    Icon(kind: card.kind, size: 19 * u)
                    Line(card.title, 15 * u)
                }
                Spacer(minLength: 0)
                if card.kind == "fees" {
                    Line(card.big, 38 * u, .bold, least: 0.45)
                    Line(card.unit, 13.5 * u, .medium)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 7 * u) {
                        Line(card.big, 52 * u)
                        Line(card.unit, 19 * u, .bold, least: 0.45)
                    }
                    .frame(height: 54 * u)
                }
                Spacer(minLength: 0)
                Rule(theme: theme, strong: true).padding(.bottom, 8 * u)
                if card.kind == "fees" {
                    Line(card.tag.isEmpty ? card.rows.first?.label ?? "" : card.tag, 14.5 * u)
                } else {
                    let first = card.rows.first
                    Line(card.top.isEmpty ? first.map { "\($0.label) · \($0.value)" } ?? "" : card.top, 14.5 * u, .bold, least: 0.75)
                    Line(card.more.isEmpty ? " " : card.more, 13.5 * u, .medium).padding(.top, 1 * u)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // ----- medium and large: the figure, and what makes it up
    var list: some View {
        Fit(theme: theme, tall: size == .large) { u in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 11 * u) {
                    Icon(kind: card.kind, size: 24 * u)
                    Line(card.title, 18 * u)
                    Spacer(minLength: 4)
                    if !card.tag.isEmpty {
                        Line(card.tag, 12 * u, .medium).foregroundStyle(Theme.cream.ink)
                            .padding(.horizontal, 10 * u).padding(.vertical, 5 * u)
                            .background(Capsule().fill(Color(rgb: 0xF6CBA9)))
                    }
                }
                .frame(height: 28 * u)
                Rule(theme: theme).padding(.top, 9 * u)
                if size == .large {
                    HStack(alignment: .firstTextBaseline, spacing: 10 * u) {
                        Line(card.big, 60 * u)
                        Line(card.unit, 22 * u)
                    }
                    .padding(.vertical, 6 * u)
                    Rule(theme: theme)
                    rows(u * 1.12, 6).padding(.top, 5 * u)
                    Spacer(minLength: 0)
                } else {
                    let count = card.big.count < 4 // a few, not an amount
                    HStack(spacing: 15 * u) {
                        VStack(alignment: .leading, spacing: (count ? -4 : 1) * u) {
                            Line(card.big, (count ? 60 : 38) * u, .bold, least: 0.45)
                            Line(card.unit, (count ? 15 : 13.5) * u, count ? .bold : .medium)
                        }
                        .frame(maxWidth: count ? 98 * u : .infinity, alignment: .leading)
                        Rule(theme: theme, upright: true).padding(.vertical, 6 * u)
                        rows(u, 3).frame(maxWidth: .infinity)
                    }
                    .padding(.top, 6 * u)
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }

    func rows(_ u: CGFloat, _ most: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(card.rows.prefix(most).enumerated()), id: \.offset) { i, r in
                if i > 0 { Rule(theme: theme) }
                Link(destination: page(r.go.isEmpty ? card.go : r.go)) {
                    HStack(spacing: 6 * u) {
                        // The shorter one is never cut
                        Line(r.label, 12.5 * u, .medium, least: 0.8).layoutPriority(r.label.count < r.value.count ? 1 : 0)
                        Spacer(minLength: 0)
                        Line(r.value, 13 * u, .bold, least: 0.75).layoutPriority(r.label.count < r.value.count ? 0 : 1)
                    }
                    .frame(height: 27 * u)
                }
            }
        }
    }
}

// Signed out, not part of their access, or nothing to count.
struct NoteFace: View {
    let kind: String
    let title: String
    let note: String
    let theme: Theme
    var body: some View {
        Fit(theme: theme) { u in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8 * u) {
                    if !kind.isEmpty { Icon(kind: kind, size: 19 * u) }
                    Line(title, 15 * u)
                }
                Spacer(minLength: 6)
                Text(note).font(face(18 * u, .bold)).lineLimit(4).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
