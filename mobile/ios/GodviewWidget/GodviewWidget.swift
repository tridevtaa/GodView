import SwiftUI
import WidgetKit

// The home screen widget: what the app's Home last showed (saved by
// lib/data/widget_sync.dart into the shared App Group). Small: the ring.
// Medium: the ring and up to three figures. A tap opens the app.
// Every widget wears the school's logo; medium and large ones its building,
// small, at the top right (both saved by the app as files).

private let group = "group.in.godview.app"

// The school's logo and its building, cut out of its hero still (saved by
// lib/data/widget_sync.dart).
struct Look {
    let logo: UIImage?
    let building: UIImage?
    static let none = Look(logo: nil, building: nil)

    static func load() -> Look {
        let d = UserDefaults(suiteName: group)
        func image(_ key: String) -> UIImage? {
            guard let path = d?.string(forKey: key), !path.isEmpty else { return nil }
            return UIImage(contentsOfFile: path)
        }
        return Look(logo: image("gv_logo"), building: image("gv_building"))
    }
}

struct Day: TimelineEntry {
    let date: Date
    let title: String
    let ring: Double?
    let ringText: String
    let ringLabel: String
    let stats: [(String, String, String)] // label, value, the page a tap opens
    let updated: String
    let color: Color
    var look: Look = .none

    var signedOut: Bool { title.isEmpty }

    static let sample = Day(
        date: Date(), title: "Your school", ring: 0.92, ringText: "212/230", ringLabel: "Present today",
        stats: [("Collected today", "₹24,500", "fees"), ("Due now", "₹4.2L", "fees"), ("Classes marked", "12/14", "attendance")],
        updated: "", color: .godviewAccent)

    static func load() -> Day {
        let d = UserDefaults(suiteName: group)
        func s(_ k: String) -> String { d?.string(forKey: k) ?? "" }
        var stats: [(String, String, String)] = []
        for i in 1...3 where !s("gv_s\(i)_label").isEmpty {
            stats.append((s("gv_s\(i)_label"), s("gv_s\(i)_value"), s("gv_s\(i)_go")))
        }
        return Day(
            date: Date(), title: s("gv_title"), ring: Double(s("gv_ring")), ringText: s("gv_ring_text"),
            ringLabel: s("gv_ring_label"), stats: stats, updated: s("gv_updated"), color: Color(hex: s("gv_color")),
            look: s("gv_title").isEmpty ? .none : .load())
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Day { .sample }
    func getSnapshot(in context: Context, completion: @escaping (Day) -> Void) {
        let day = Day.load()
        completion(context.isPreview && day.signedOut ? .sample : day)
    }
    // Fresh figures from the widget function, then again in 15 minutes (iOS
    // may stretch that). Offline or failing: what the app last saved.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Day>) -> Void) {
        let next = Date().addingTimeInterval(15 * 60)
        refreshIfStale {
            completion(Timeline(entries: [Day.load()], policy: .after(next)))
        }
    }
}

// One fetch serves every Godview widget: skipped when another widget (or the
// app) fetched in the last 10 minutes.
func refreshIfStale(_ done: @escaping () -> Void) {
    let d = UserDefaults(suiteName: group)
    let last = (Double(d?.string(forKey: "gv_fetched") ?? "") ?? 0) / 1000
    if Date().timeIntervalSince1970 - last < 10 * 60 { return done() }
    refresh(done)
}

// Asks the widget function for this person's figures and keeps them in the
// App Group, as the app does (lib/data/widget_sync.dart).
func refresh(_ done: @escaping () -> Void) {
    guard let d = UserDefaults(suiteName: group),
          let key = d.string(forKey: "gv_key"), !key.isEmpty,
          let api = d.string(forKey: "gv_api"), let url = URL(string: api) else { return done() }
    var req = URLRequest(url: url, timeoutInterval: 20)
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue(d.string(forKey: "gv_apikey") ?? "", forHTTPHeaderField: "apikey")
    req.httpBody = try? JSONSerialization.data(withJSONObject: ["key": key])
    URLSession.shared.dataTask(with: req) { data, response, _ in
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 {
            // Signed out elsewhere, or the key was forgotten.
            d.set("", forKey: "gv_title")
            d.set("", forKey: "gv_key")
            for k in cardKinds { d.set("", forKey: "gv_card_\(k)") }
        } else if code == 200, let data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            d.set(j["title"] as? String ?? "", forKey: "gv_title")
            d.set(j["ring_label"] as? String ?? "", forKey: "gv_ring_label")
            if let r = j["ring"] as? Double {
                let v = min(max(r, 0), 1)
                d.set(String(format: "%.3f", v), forKey: "gv_ring")
                d.set(j["ring_text"] as? String ?? "–", forKey: "gv_ring_text")
            } else {
                d.set("", forKey: "gv_ring")
                d.set("–", forKey: "gv_ring_text")
            }
            let stats = j["stats"] as? [[String: Any]] ?? []
            for i in 0..<3 {
                d.set(i < stats.count ? stats[i]["label"] as? String ?? "" : "", forKey: "gv_s\(i + 1)_label")
                d.set(i < stats.count ? stats[i]["value"] as? String ?? "" : "", forKey: "gv_s\(i + 1)_value")
                d.set(i < stats.count ? stats[i]["go"] as? String ?? "" : "", forKey: "gv_s\(i + 1)_go")
            }
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "h:mm a"
            d.set("Updated " + f.string(from: Date()).lowercased(), forKey: "gv_updated")
            let cards = j["cards"] as? [String: Any] ?? [:]
            for k in cardKinds {
                if let c = cards[k], let data = try? JSONSerialization.data(withJSONObject: c) {
                    d.set(String(data: data, encoding: .utf8), forKey: "gv_card_\(k)")
                }
            }
            d.set(String(Int(Date().timeIntervalSince1970 * 1000)), forKey: "gv_fetched")
        }
        done()
    }.resume()
}

// A tap opens the page it's about (the app routes ?go= as a notification's).
func page(_ go: String) -> URL {
    URL(string: "in.godview.app://widget?homeWidget&go=\(go.isEmpty ? "home" : go)")!
}

let ink = Color(red: 0.067, green: 0.067, blue: 0.067)
let ink3 = Color(red: 0.42, green: 0.42, blue: 0.42)
let track = Color(red: 0.925, green: 0.93, blue: 0.953)

struct Ring: View {
    let share: Double?
    let text: String
    let color: Color
    let size: CGFloat
    init(day: Day, size: CGFloat) {
        self.init(share: day.ring, text: day.ringText, color: day.color, size: size)
    }
    init(share: Double?, text: String, color: Color, size: CGFloat) {
        self.share = share
        self.text = text
        self.color = color
        self.size = size
    }
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: size * 0.11)
            Circle()
                .trim(from: 0, to: CGFloat(share ?? 0))
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(text.isEmpty ? "–" : text)
                .font(.system(size: size * 0.24, weight: .heavy, design: .rounded))
                .foregroundColor(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, size * 0.16)
        }
        .frame(width: size, height: size)
    }
}

// The logo, small, on a white tile (it reads on the photo too).
struct Logo: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFit()
                .padding(size * 0.08)
                .frame(width: size, height: size)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        }
    }
}

// A title with the logo before it.
struct Titled: View {
    let logo: UIImage?
    let title: String
    let color: Color
    var size: CGFloat = 13
    var body: some View {
        HStack(spacing: 6) {
            Logo(image: logo, size: size + 5)
            Text(title).font(.system(size: size, weight: .bold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
}

// Medium and large: the title on the left (the logo before it, when it was
// updated under it) and the school's building, small, on the right.
struct Head: View {
    let look: Look
    let title: String
    let color: Color
    let updated: String
    let height: CGFloat
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Titled(logo: look.logo, title: title, color: color, size: 14)
                if !updated.isEmpty {
                    Text(updated).font(.system(size: 9.5)).foregroundColor(ink3.opacity(0.8)).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let b = look.building {
                Image(uiImage: b).resizable().interpolation(.high).scaledToFit()
                    .frame(maxWidth: height * 2.4, maxHeight: height, alignment: .trailing)
                    .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
            }
        }
        .frame(height: height)
    }
}

struct GodviewWidgetView: View {
    @Environment(\.widgetFamily) var family
    let day: Day

    var body: some View {
        Group {
            if day.signedOut {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Godview").font(.system(size: 15, weight: .bold)).foregroundColor(ink)
                    Spacer()
                    Text("Open Godview to see your day here.").font(.system(size: 13)).foregroundColor(ink3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if family == .systemSmall {
                VStack(alignment: .leading, spacing: 0) {
                    Titled(logo: day.look.logo, title: day.title, color: ink)
                    Spacer(minLength: 6)
                    HStack { Spacer(); Ring(day: day, size: 72); Spacer() }
                    Spacer(minLength: 6)
                    Text(day.ringLabel).font(.system(size: 11, weight: .semibold)).foregroundColor(ink3)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Head(look: day.look, title: day.title, color: ink, updated: day.updated, height: 38)
                    Spacer(minLength: 6)
                    figures(ring: 60)
                }
            }
        }
        .padding(16)
        // Small: the whole widget is the ring, so attendance. Medium: the
        // ring and each figure are links; anywhere else opens Home.
        .widgetURL(page(day.signedOut ? "home" : family == .systemSmall ? "attendance" : "home"))
        .containerBackground(for: .widget) { Color.white }
    }

    // The ring (attendance) and up to three figures, each a link.
    func figures(ring: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Link(destination: page("attendance")) {
                VStack(spacing: 4) {
                    Ring(day: day, size: ring)
                    Text(day.ringLabel).font(.system(size: 10.5, weight: .semibold)).foregroundColor(ink3).lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(day.stats.enumerated()), id: \.offset) { _, s in
                    Link(destination: page(s.2)) {
                        HStack {
                            Text(s.0).font(.system(size: 12)).foregroundColor(ink3).lineLimit(1)
                            Spacer(minLength: 6)
                            Text(s.1).font(.system(size: 14, weight: .bold)).foregroundColor(ink).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}

@main
struct GodviewWidgets: WidgetBundle {
    var body: some Widget {
        GodviewWidget()
        FeesWidget()
        AttendanceWidget()
        PlanWidget()
        MessagesWidget()
    }
}

struct GodviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GodviewWidget", provider: Provider()) { day in
            GodviewWidgetView(day: day)
        }
        .configurationDisplayName("Godview")
        .description("Today's attendance and what matters most, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

extension Color {
    static let godviewAccent = Color(red: 30 / 255, green: 41 / 255, blue: 59 / 255)

    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        guard h.count == 6, Scanner(string: h).scanHexInt64(&v) else {
            self = .godviewAccent
            return
        }
        self = Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// ------------------------------------------------------------- the cards

// Fees, Attendance, Today's plan and Messages: one look, filled in by the
// widget function for the person (lib/data/widget_sync.dart saves them too).
let cardKinds = ["fees", "attendance", "plan", "messages"]

struct CardRow { let label: String; let value: String; let go: String }

struct Card: TimelineEntry {
    let date: Date
    let title: String
    let big: String
    let bigLabel: String
    let ring: Double?
    let rows: [CardRow]
    let go: String
    let note: String
    let color: Color
    let updated: String
    let signedOut: Bool
    var look: Look = .none

    static func load(_ kind: String) -> Card {
        let d = UserDefaults(suiteName: group)
        let color = Color(hex: d?.string(forKey: "gv_color") ?? "")
        let updated = d?.string(forKey: "gv_updated") ?? ""
        guard let s = d?.string(forKey: "gv_card_\(kind)"), let data = s.data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              !(d?.string(forKey: "gv_title") ?? "").isEmpty else {
            return Card(date: Date(), title: "Godview", big: "", bigLabel: "", ring: nil, rows: [], go: "home",
                        note: "Open Godview to see this here.", color: color, updated: "", signedOut: true)
        }
        let rows = (j["rows"] as? [[String: Any]] ?? []).map {
            CardRow(label: $0["label"] as? String ?? "", value: $0["value"] as? String ?? "", go: $0["go"] as? String ?? "")
        }
        return Card(date: Date(), title: j["title"] as? String ?? "", big: j["big"] as? String ?? "",
                    bigLabel: j["big_label"] as? String ?? "", ring: j["ring"] as? Double, rows: rows,
                    go: j["go"] as? String ?? "home", note: j["note"] as? String ?? "", color: color,
                    updated: updated, signedOut: false, look: .load())
    }

    static func sample(_ kind: String) -> Card {
        let c = Color.godviewAccent
        switch kind {
        case "fees":
            return Card(date: Date(), title: "Fees", big: "₹24,500", bigLabel: "collected today · 6 payments", ring: nil,
                        rows: [CardRow(label: "Due now", value: "₹4.2L", go: ""), CardRow(label: "Overdue", value: "18 students", go: ""), CardRow(label: "Last 7 days", value: "₹1.8L", go: "")],
                        go: "fees", note: "", color: c, updated: "", signedOut: false)
        case "attendance":
            return Card(date: Date(), title: "Attendance", big: "212/230", bigLabel: "present today", ring: 0.92,
                        rows: [CardRow(label: "Still to mark", value: "2 classes", go: ""), CardRow(label: "Grade 5 · A", value: "Not marked", go: ""), CardRow(label: "Grade 7 · B", value: "Not marked", go: "")],
                        go: "attendance", note: "", color: c, updated: "", signedOut: false)
        case "plan":
            return Card(date: Date(), title: "Today’s periods", big: "5", bigLabel: "periods today", ring: nil,
                        rows: [CardRow(label: "Period 1", value: "Maths · Grade 6 · A", go: ""), CardRow(label: "Period 3", value: "Science · Grade 7 · B", go: ""), CardRow(label: "Period 5", value: "Maths · Grade 8 · A", go: "")],
                        go: "timetable", note: "", color: c, updated: "", signedOut: false)
        default:
            return Card(date: Date(), title: "Messages", big: "3", bigLabel: "parents waiting on a reply", ring: nil,
                        rows: [CardRow(label: "Aarav", value: "2 new", go: ""), CardRow(label: "Siya", value: "Request", go: ""), CardRow(label: "Kabir", value: "1 new", go: "")],
                        go: "inbox", note: "", color: c, updated: "", signedOut: false)
        }
    }
}

struct CardProvider: TimelineProvider {
    let kind: String
    func placeholder(in context: Context) -> Card { .sample(kind) }
    func getSnapshot(in context: Context, completion: @escaping (Card) -> Void) {
        let card = Card.load(kind)
        completion(context.isPreview && card.signedOut ? .sample(kind) : card)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Card>) -> Void) {
        let next = Date().addingTimeInterval(15 * 60)
        refreshIfStale {
            completion(Timeline(entries: [Card.load(kind)], policy: .after(next)))
        }
    }
}

struct CardView: View {
    @Environment(\.widgetFamily) var family
    let card: Card

    var rowsShown: Int { family == .systemLarge ? 6 : family == .systemMedium ? 3 : 0 }

    var body: some View {
        Group {
            if family == .systemSmall || card.signedOut {
                small
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Head(look: card.look, title: card.title, color: card.color, updated: card.updated, height: family == .systemLarge ? 66 : 38)
                    if card.big.isEmpty && !card.note.isEmpty {
                        Spacer(minLength: 6)
                        Text(card.note).font(.system(size: 13)).foregroundColor(ink3).lineLimit(3)
                        Spacer(minLength: 0)
                    } else if family == .systemLarge {
                        // The figure near the top, the list right under it.
                        headline(ring: 76).padding(.top, 16)
                        list.padding(.top, 16)
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 6)
                        HStack(alignment: .center, spacing: 14) {
                            headline(ring: 58).frame(width: 112, alignment: .leading)
                            list
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(16)
        .widgetURL(page(card.signedOut ? "home" : card.go))
        .containerBackground(for: .widget) { Color.white }
    }

    // Small, or signed out: the title, then the figure (or a note).
    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            Titled(logo: card.signedOut ? nil : card.look.logo, title: card.title, color: card.signedOut ? ink : card.color)
            if card.signedOut || (card.big.isEmpty && !card.note.isEmpty) {
                Spacer(minLength: 6)
                Text(card.note).font(.system(size: 13)).foregroundColor(ink3).lineLimit(3)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 4)
                headline(ring: 70, compact: true)
                Spacer(minLength: 0)
            }
        }
    }

    // The big figure: in a ring when it's a share (attendance).
    @ViewBuilder func headline(ring size: CGFloat, compact: Bool = false) -> some View {
        if let r = card.ring {
            VStack(alignment: compact ? .center : .leading, spacing: 4) {
                Ring(share: r, text: card.big, color: card.color, size: size)
                Text(card.bigLabel).font(.system(size: 10.5, weight: .semibold)).foregroundColor(ink3).lineLimit(1)
            }
            .frame(maxWidth: compact ? .infinity : nil)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(card.big).font(.system(size: family == .systemLarge ? 36 : 28, weight: .heavy, design: .rounded)).foregroundColor(ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(card.bigLabel).font(.system(size: 11, weight: .medium)).foregroundColor(ink3).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var list: some View {
        VStack(alignment: .leading, spacing: 7) {
            if card.rows.isEmpty && !card.note.isEmpty {
                Text(card.note).font(.system(size: 12)).foregroundColor(ink3).lineLimit(2)
            }
            ForEach(Array(card.rows.prefix(rowsShown).enumerated()), id: \.offset) { _, r in
                Link(destination: page(r.go.isEmpty ? card.go : r.go)) {
                    HStack(spacing: 6) {
                        Text(r.label).font(.system(size: 12)).foregroundColor(ink3).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(r.value).font(.system(size: 12.5, weight: .bold)).foregroundColor(ink).lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// kind "GodviewFees" etc., as lib/data/widget_sync.dart names them.
func cardWidget(_ kind: String, _ name: String, _ about: String, large: Bool = false) -> some WidgetConfiguration {
    StaticConfiguration(kind: "Godview" + kind.prefix(1).uppercased() + kind.dropFirst(), provider: CardProvider(kind: kind)) { card in
        CardView(card: card)
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies(large ? [.systemSmall, .systemMedium, .systemLarge] : [.systemSmall, .systemMedium])
    .contentMarginsDisabled()
}

struct FeesWidget: Widget {
    var body: some WidgetConfiguration { cardWidget("fees", "Fees", "Fees collected and due, or what’s due for your child.") }
}

struct AttendanceWidget: Widget {
    var body: some WidgetConfiguration { cardWidget("attendance", "Attendance", "Who’s present today, or your child’s month.") }
}

struct PlanWidget: Widget {
    var body: some WidgetConfiguration { cardWidget("plan", "Today’s plan", "Today’s periods, or what’s coming up.", large: true) }
}

struct MessagesWidget: Widget {
    var body: some WidgetConfiguration { cardWidget("messages", "Messages", "Parents waiting on a reply, or what’s new from school.", large: true) }
}
