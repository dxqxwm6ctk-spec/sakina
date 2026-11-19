import SwiftUI
import WidgetKit

// Data is written by lib/services/widgets_sync.dart through the home_widget package
// into the shared App Group "group.app.sakina".
private let store = UserDefaults(suiteName: "group.app.sakina")

private let paper = Color(red: 0.965, green: 0.949, blue: 0.918)
private let ink = Color(red: 0.118, green: 0.141, blue: 0.125)
private let muted = Color(red: 0.42, green: 0.416, blue: 0.384)
private let green = Color(red: 0.184, green: 0.353, blue: 0.294)
private let gold = Color(red: 0.69, green: 0.541, blue: 0.306)

struct SakinaEntry: TimelineEntry {
    let date: Date
    let nextName: String
    let nextTime: String
    let nextAt: Date
    let wirdPct: Int
    let wirdLabel: String
    let ayahText: String
    let ayahRef: String
    let city: String
    let continueLabel: String
    let prayers: [(String, String, Bool)]

    static func load(_ date: Date = Date()) -> SakinaEntry {
        let s = store
        let prayers = (s?.string(forKey: "prayers") ?? "").split(separator: ";").compactMap { row -> (String, String, Bool)? in
            let p = row.split(separator: "|").map(String.init)
            return p.count == 3 ? (p[0], p[1], p[2] == "1") : nil
        }
        let epoch = (s?.object(forKey: "next_epoch") as? NSNumber)?.doubleValue ?? 0
        return SakinaEntry(
            date: date,
            nextName: s?.string(forKey: "next_name") ?? "—",
            nextTime: s?.string(forKey: "next_time") ?? "",
            nextAt: Date(timeIntervalSince1970: epoch / 1000),
            wirdPct: (s?.object(forKey: "wird_pct") as? NSNumber)?.intValue ?? 0,
            wirdLabel: s?.string(forKey: "wird_label") ?? "ورد اليوم",
            ayahText: s?.string(forKey: "ayah_text") ?? "أَلَا بِذِكۡرِ ٱللَّهِ تَطۡمَئِنُّ ٱلۡقُلُوبُ",
            ayahRef: s?.string(forKey: "ayah_ref") ?? "الرعد · ٢٨",
            city: s?.string(forKey: "city") ?? "",
            continueLabel: s?.string(forKey: "continue_label") ?? "",
            prayers: prayers
        )
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SakinaEntry { .load() }
    func getSnapshot(in context: Context, completion: @escaping (SakinaEntry) -> Void) { completion(.load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SakinaEntry>) -> Void) {
        let entry = SakinaEntry.load()
        let refresh = min(entry.nextAt, Date().addingTimeInterval(30 * 60))
        completion(Timeline(entries: [entry], policy: .after(max(refresh, Date().addingTimeInterval(60)))))
    }
}

struct NextPrayerView: View {
    let e: SakinaEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("الصلاة القادمة").font(.system(size: 11)).foregroundColor(muted)
            Spacer()
            Text(e.nextName).font(.custom("Amiri-Bold", size: 28)).foregroundColor(ink)
            Text(e.nextTime).font(.system(size: 15, weight: .semibold)).foregroundColor(ink)
            Text(e.nextAt, style: .relative).font(.system(size: 11)).foregroundColor(gold)
        }.frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
    }
}

struct WirdView: View {
    let e: SakinaEntry
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(paper.opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: CGFloat(e.wirdPct) / 100).stroke(Color(red: 0.85, green: 0.725, blue: 0.494), lineWidth: 6).rotationEffect(.degrees(-90))
                Text("\(e.wirdPct)٪").font(.system(size: 22, weight: .semibold)).foregroundColor(paper)
            }.frame(width: 86, height: 86)
            Text(e.wirdLabel).font(.system(size: 12)).foregroundColor(Color(red: 0.79, green: 0.84, blue: 0.81))
        }
    }
}

struct AyahView: View {
    let e: SakinaEntry
    var body: some View {
        VStack(spacing: 6) {
            Text("آية اليوم").font(.system(size: 11)).foregroundColor(muted).frame(maxWidth: .infinity, alignment: .trailing)
            Spacer()
            Text(e.ayahText).font(.custom("KFGQPCHAFSUthmanicScript-Regula", size: 20)).multilineTextAlignment(.center).foregroundColor(ink).lineSpacing(6)
            Spacer()
            Text(e.ayahRef).font(.system(size: 11)).foregroundColor(muted)
        }
    }
}

struct PrayerDayView: View {
    let e: SakinaEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(e.city).font(.system(size: 11)).foregroundColor(muted)
            Text("أوقات الصلاة").font(.custom("Amiri-Bold", size: 20)).foregroundColor(ink)
            ForEach(Array(e.prayers.enumerated()), id: \.offset) { _, p in
                HStack {
                    Text(p.0)
                    Spacer()
                    Text(p.1)
                }
                .font(.system(size: 13, weight: p.2 ? .semibold : .regular))
                .foregroundColor(p.2 ? paper : ink.opacity(0.8))
                .padding(.horizontal, 12).frame(height: 32)
                .background(p.2 ? green : Color.clear).cornerRadius(10)
            }
            Spacer()
            Text(e.continueLabel).font(.system(size: 12, weight: .semibold)).foregroundColor(ink)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.93, green: 0.906, blue: 0.855)).cornerRadius(14)
        }.environment(\.layoutDirection, .rightToLeft)
    }
}

extension View {
    @ViewBuilder func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) { containerBackground(color, for: .widget) } else { padding().background(color) }
    }
}

struct NextPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaWidgets", provider: Provider()) { NextPrayerView(e: $0).widgetBackground(paper) }
            .configurationDisplayName("الصلاة القادمة").supportedFamilies([.systemSmall])
    }
}

struct WirdWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaWird", provider: Provider()) { WirdView(e: $0).widgetBackground(green) }
            .configurationDisplayName("ورد اليوم").supportedFamilies([.systemSmall])
    }
}

struct AyahWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaAyah", provider: Provider()) { AyahView(e: $0).widgetBackground(paper) }
            .configurationDisplayName("آية اليوم").supportedFamilies([.systemMedium])
    }
}

struct PrayerDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaPrayerDay", provider: Provider()) { PrayerDayView(e: $0).widgetBackground(paper) }
            .configurationDisplayName("الصلاة والورد").supportedFamilies([.systemLarge])
    }
}

@main
struct SakinaWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        WirdWidget()
        AyahWidget()
        PrayerDayWidget()
    }
}
