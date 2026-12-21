import SwiftUI
import WidgetKit

// The home screen widget: what the app's Home last showed (saved by
// lib/data/widget_sync.dart into the shared App Group). Small: the ring.
// Medium: the ring and up to three figures. A tap opens the app.

private let group = "group.in.godview.app"

struct Day: TimelineEntry {
    let date: Date
    let title: String
    let ring: Double?
    let ringText: String
    let ringLabel: String
    let stats: [(String, String, String)] // label, value, the page a tap opens
    let updated: String
    let color: Color

    var signedOut: Bool { title.isEmpty }

    static let sample = Day(
        date: Date(), title: "Your school", ring: 0.92, ringText: "212/230", ringLabel: "Present today",
        stats: [("Collected today", "₹24,500", "fees"), ("Due now", "₹4.2L", "fees"), ("Classes marked", "12/14", "attendance")],
        updated: "", color: Color(red: 0.30, green: 0.35, blue: 0.94))

    static func load() -> Day {
        let d = UserDefaults(suiteName: group)
        func s(_ k: String) -> String { d?.string(forKey: k) ?? "" }
        var stats: [(String, String, String)] = []
        for i in 1...3 where !s("gv_s\(i)_label").isEmpty {
            stats.append((s("gv_s\(i)_label"), s("gv_s\(i)_value"), s("gv_s\(i)_go")))
        }
        return Day(
            date: Date(), title: s("gv_title"), ring: Double(s("gv_ring")), ringText: s("gv_ring_text"),
            ringLabel: s("gv_ring_label"), stats: stats, updated: s("gv_updated"), color: Color(hex: s("gv_color")))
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
        refresh {
            completion(Timeline(entries: [Day.load()], policy: .after(next)))
        }
    }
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
        }
        done()
    }.resume()
}

// A tap opens the page it's about (the app routes ?go= as a notification's).
func page(_ go: String) -> URL {
    URL(string: "in.godview.app://widget?homeWidget&go=\(go.isEmpty ? "home" : go)")!
}

private let ink = Color(red: 0.067, green: 0.067, blue: 0.067)
private let ink3 = Color(red: 0.42, green: 0.42, blue: 0.42)
private let track = Color(red: 0.925, green: 0.93, blue: 0.953)

struct Ring: View {
    let day: Day
    let size: CGFloat
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: size * 0.11)
            Circle()
                .trim(from: 0, to: CGFloat(day.ring ?? 0))
                .stroke(day.color, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(day.ringText.isEmpty ? "–" : day.ringText)
                .font(.system(size: size * 0.24, weight: .heavy, design: .rounded))
                .foregroundColor(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, size * 0.16)
        }
        .frame(width: size, height: size)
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
                    Text(day.title).font(.system(size: 13, weight: .bold)).foregroundColor(ink).lineLimit(1)
                    Spacer(minLength: 6)
                    HStack { Spacer(); Ring(day: day, size: 72); Spacer() }
                    Spacer(minLength: 6)
                    Text(day.ringLabel).font(.system(size: 11, weight: .semibold)).foregroundColor(ink3)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day.title).font(.system(size: 14, weight: .bold)).foregroundColor(ink).lineLimit(1)
                    Spacer(minLength: 8)
                    HStack(alignment: .center, spacing: 16) {
                        Link(destination: page("attendance")) {
                            VStack(spacing: 4) {
                                Ring(day: day, size: 74)
                                Text(day.ringLabel).font(.system(size: 10.5, weight: .semibold)).foregroundColor(ink3).lineLimit(1)
                            }
                        }
                        VStack(alignment: .leading, spacing: 7) {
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
                    Spacer(minLength: 6)
                    Text(day.updated).font(.system(size: 9.5)).foregroundColor(ink3.opacity(0.8))
                }
            }
        }
        // Small: the whole widget is the ring, so attendance. Medium: the
        // ring and each figure are links; anywhere else opens Home.
        .widgetURL(page(day.signedOut ? "home" : family == .systemSmall ? "attendance" : "home"))
        .containerBackground(for: .widget) { Color.white }
    }
}

@main
struct GodviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GodviewWidget", provider: Provider()) { day in
            GodviewWidgetView(day: day)
        }
        .configurationDisplayName("Godview")
        .description("Today's attendance and what matters most, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        guard h.count == 6, Scanner(string: h).scanHexInt64(&v) else {
            self = Color(red: 0.30, green: 0.35, blue: 0.94)
            return
        }
        self = Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
