import SwiftUI
import WidgetKit

// The home screen widgets: what the app's Home last showed (saved by
// lib/data/widget_sync.dart into the shared App Group), refreshed by
// themselves. A tap opens the page it's about. How they look: WidgetFaces.swift.

private let group = "group.in.godview.app"

private func saved(_ key: String) -> String { UserDefaults(suiteName: group)?.string(forKey: key) ?? "" }

struct Day: TimelineEntry {
    let date: Date
    let title: String
    let ring: Double?
    let child: Bool // about one child (a parent's), not a school
    let stats: [(String, String, String)] // label, value, the page a tap opens
    let updated: String
    var logo: UIImage?

    var signedOut: Bool { title.isEmpty }

    static let sample = Day(
        date: Date(), title: "Aarav Shah", ring: 0.94, child: true,
        stats: [("Fees due", "₹11,860", "fees")], updated: "Updated 10:01 am")

    static func load() -> Day {
        var stats: [(String, String, String)] = []
        for i in 1...3 where !saved("gv_s\(i)_label").isEmpty {
            stats.append((saved("gv_s\(i)_label"), saved("gv_s\(i)_value"), saved("gv_s\(i)_go")))
        }
        let child = saved("gv_ring_label") == "Present this month"
        return Day(
            date: Date(), title: saved("gv_title"), ring: Double(saved("gv_ring")), child: child,
            stats: stats, updated: saved("gv_updated"), logo: child ? nil : UIImage(contentsOfFile: saved("gv_logo")))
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

struct GodviewWidgetView: View {
    @Environment(\.widgetFamily) var family
    let day: Day

    var body: some View {
        SummaryFace(day: day, small: family == .systemSmall)
            .widgetURL(page("home"))
            .containerBackground(for: .widget) { Theme.navy.back }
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

// ------------------------------------------------------------- the cards

// Fees, Attendance, Today's plan and Messages: one look, filled in by the
// widget function for the person (lib/data/widget_sync.dart saves them too).
let cardKinds = ["fees", "attendance", "plan", "messages"]

struct CardRow { let label: String; let value: String; var go = "" }

struct Card: TimelineEntry {
    let date = Date()
    let kind: String
    var title = "Godview"
    var big = ""
    var unit = "" // the word beside the big figure
    var tag = "" // the pill at the top right
    var top = "" // the newest thing, on a small widget
    var more = "" // and how many others
    var who = "" // the child, on theirs
    var ring: Double?
    var rows: [CardRow] = []
    var go = "home"
    var note = ""
    var signedOut = false

    // Nothing to count: only the note.
    var quiet: Bool { rows.isEmpty && !note.isEmpty }

    static func load(_ kind: String) -> Card {
        guard let data = saved("gv_card_\(kind)").data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], !saved("gv_title").isEmpty else {
            return Card(kind: kind, note: "Open Godview to see this here.", signedOut: true)
        }
        func text(_ key: String) -> String { j[key] as? String ?? "" }
        let rows = (j["rows"] as? [[String: Any]] ?? []).map {
            CardRow(label: $0["label"] as? String ?? "", value: $0["value"] as? String ?? "", go: $0["go"] as? String ?? "")
        }
        return Card(
            kind: kind, title: text("title"), big: text("big"), unit: text("unit").isEmpty ? text("big_label").prefix(1).uppercased() + text("big_label").dropFirst() : text("unit"),
            tag: text("tag"), top: text("top"), more: text("more"), who: text("who"), ring: j["ring"] as? Double,
            rows: rows, go: text("go").isEmpty ? "home" : text("go"), note: text("note"))
    }

    static func sample(_ kind: String) -> Card {
        switch kind {
        case "fees":
            return Card(kind: kind, title: "Fees", big: "₹11,860", unit: "Due now", tag: "Due 10 Sep",
                        rows: [CardRow(label: "Tuition", value: "₹9,000"), CardRow(label: "Transport", value: "₹2,000"), CardRow(label: "Other", value: "₹860")], go: "fees")
        case "attendance":
            return Card(kind: kind, title: "Attendance", big: "17/18", unit: "days", who: "Aarav Shah", ring: 0.944,
                        rows: [CardRow(label: "Absent", value: "1"), CardRow(label: "Late", value: "0"), CardRow(label: "On leave", value: "0")], go: "attendance")
        case "plan":
            return Card(kind: kind, title: "Today’s periods", big: "6", unit: "periods", top: "Maths", more: "+ 5 more",
                        rows: ["Maths", "English", "Science", "Hindi", "Art", "Games"].enumerated().map { CardRow(label: "Period \($0.offset + 1)", value: $0.element) }, go: "timetable")
        default:
            return Card(kind: kind, title: "What’s new", big: "3", unit: "updates", top: "PTM tomorrow", more: "+ 2 more",
                        rows: [CardRow(label: "Notices", value: "1 new"), CardRow(label: "Homework", value: "1 new"), CardRow(label: "Results", value: "1 new")], go: "inbox")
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

    var body: some View {
        CardFace(card: card, size: family == .systemSmall ? .small : family == .systemLarge ? .large : .medium)
            .widgetURL(page(card.signedOut ? "home" : card.go))
            .containerBackground(for: .widget) { Theme.of(card.kind).back }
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
