import SwiftUI
import WidgetKit

// Data is written by lib/services/widgets_sync.dart through the home_widget package
// into the shared App Group "group.app.alhasan.sakina".
private let store = UserDefaults(suiteName: "group.app.alhasan.sakina")

private let paper = Color(red: 0.965, green: 0.949, blue: 0.918)
private let ink = Color(red: 0.118, green: 0.141, blue: 0.125)
private let muted = Color(red: 0.42, green: 0.416, blue: 0.384)
private let green = Color(red: 0.184, green: 0.353, blue: 0.294)
private let gold = Color(red: 0.69, green: 0.541, blue: 0.306)

/// One prayer slot from the `tl_n` blocks written by widgets_sync.dart.
struct Slot { let key: String; let name: String; let time: String; let at: Date }
struct Day { let date: String; let hijriDay: String; let hijriMonth: String; let label: String; let slots: [Slot] }

private func loadDays() -> [Day] {
    (0..<3).compactMap { i -> Day? in
        let lines = (store?.string(forKey: "tl_\(i)") ?? "").split(separator: "\n").map(String.init)
        guard let head = lines.first?.components(separatedBy: "|"), head.count >= 4 else { return nil }
        let slots = lines.dropFirst().compactMap { l -> Slot? in
            let p = l.components(separatedBy: "|")
            guard p.count == 4, let ms = Double(p[3]) else { return nil }
            return Slot(key: p[0], name: p[1], time: p[2], at: Date(timeIntervalSince1970: ms / 1000))
        }
        return Day(date: head[0], hijriDay: head[1], hijriMonth: head[2], label: head[3], slots: slots)
    }
}

private func dayKey(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: d)
}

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
    var days: [Day] = []
    var continueSurah = "سورة الفاتحة"
    var continueSub = ""

    /// Today's block (by the entry date), falling back to the first one stored.
    var day: Day? { days.first(where: { $0.date == dayKey(date) }) ?? days.first }
    private var upcoming: [Slot] {
        let i = days.firstIndex(where: { $0.date == dayKey(date) }) ?? 0
        return days.dropFirst(i).flatMap { $0.slots }
    }
    var next: Slot? { upcoming.first(where: { $0.at > date }) }
    var current: Slot? { day?.slots.last(where: { $0.at <= date }) }

    static func load(_ date: Date = Date()) -> SakinaEntry {
        let s = store
        let prayers = (s?.string(forKey: "prayers") ?? "").split(separator: ";").compactMap { row -> (String, String, Bool)? in
            let p = row.split(separator: "|").map(String.init)
            return p.count == 3 ? (p[0], p[1], p[2] == "1") : nil
        }
        let epoch = (s?.object(forKey: "next_epoch") as? NSNumber)?.doubleValue ?? 0
        var e = SakinaEntry(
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
        e.days = loadDays()
        e.continueSurah = s?.string(forKey: "continue_surah") ?? e.continueSurah
        e.continueSub = s?.string(forKey: "continue_sub") ?? ""
        return e
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SakinaEntry { .load() }
    func getSnapshot(in context: Context, completion: @escaping (SakinaEntry) -> Void) { completion(.load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SakinaEntry>) -> Void) {
        // One entry now and one at every coming prayer, so the next/current highlight moves on its own.
        let now = Date()
        let first = SakinaEntry.load(now)
        let times = first.days.flatMap { $0.slots.map(\.at) }.filter { $0 > now }.prefix(14)
        let entries = [first] + times.map { SakinaEntry.load($0.addingTimeInterval(1)) }
        completion(Timeline(entries: entries, policy: .after(times.last ?? now.addingTimeInterval(30 * 60))))
    }
}

struct NextPrayerView: View {
    let e: SakinaEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("الصلاة القادمة").font(.system(size: 11)).foregroundColor(muted)
            Spacer()
            Text(e.next?.name ?? e.nextName).font(.custom("Amiri-Bold", size: 28)).foregroundColor(ink)
            Text(e.next?.time ?? e.nextTime).font(.system(size: 15, weight: .semibold)).foregroundColor(ink)
            Text(e.next?.at ?? e.nextAt, style: .relative).font(.system(size: 11)).foregroundColor(gold)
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

// MARK: - مواقيت اليوم (medium): next prayer, Hijri date, countdown, the day's six slots

private struct Palette {
    let bg, ink, muted, gold, cell, next, rule: Color
    static func of(_ scheme: ColorScheme) -> Palette {
        scheme == .dark
            ? Palette(bg: Color(red: 0.11, green: 0.106, blue: 0.098), ink: Color(red: 0.95, green: 0.933, blue: 0.9),
                      muted: Color(red: 0.6, green: 0.584, blue: 0.545), gold: Color(red: 0.851, green: 0.698, blue: 0.435),
                      cell: Color.white.opacity(0.08), next: Color(red: 0.851, green: 0.698, blue: 0.435).opacity(0.16),
                      rule: Color.white.opacity(0.18))
            : Palette(bg: Color(red: 0.988, green: 0.965, blue: 0.918), ink: Color(red: 0.118, green: 0.141, blue: 0.125),
                      muted: Color(red: 0.42, green: 0.416, blue: 0.384), gold: Color(red: 0.62, green: 0.455, blue: 0.251),
                      cell: Color.black.opacity(0.05), next: Color(red: 0.62, green: 0.455, blue: 0.251).opacity(0.14),
                      rule: Color.black.opacity(0.12))
    }
}

struct PrayerTimelineView: View {
    let e: SakinaEntry
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let c = Palette.of(scheme)
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.next?.name ?? "—").font(.system(size: 17, weight: .bold)).foregroundColor(c.gold)
                    Text(e.next?.time ?? "").font(.system(size: 16, weight: .medium)).foregroundColor(c.ink)
                }
                Rectangle().fill(c.rule).frame(width: 1, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.day?.hijriDay ?? "").font(.system(size: 18, weight: .bold)).foregroundColor(c.ink)
                    Text(e.day?.hijriMonth ?? "").font(.system(size: 12)).foregroundColor(c.muted)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("بعد").font(.system(size: 12)).foregroundColor(c.ink)
                    if let n = e.next {
                        Text(n.at, style: .timer).font(.system(size: 19, weight: .bold))
                            .foregroundColor(c.gold).multilineTextAlignment(.trailing).frame(maxWidth: 90, alignment: .trailing)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            HStack(spacing: 4) {
                ForEach(Array((e.day?.slots ?? []).enumerated()), id: \.offset) { _, s in
                    let isNext = e.next?.at == s.at
                    let isCurrent = e.current?.at == s.at
                    VStack(spacing: 3) {
                        Text(s.name).font(.system(size: 12, weight: isNext ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(s.time).font(.system(size: 13, weight: isNext ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundColor(isNext ? c.gold : c.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(isNext ? c.next : (isCurrent ? c.cell : Color.clear)))
                }
            }
            Text([e.day?.label, e.city.isEmpty ? nil : e.city].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 10)).foregroundColor(c.muted).lineLimit(1)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct TimelineWidgetEntryView: View {
    let e: SakinaEntry
    @Environment(\.colorScheme) var scheme
    var body: some View { PrayerTimelineView(e: e).widgetBackground(Palette.of(scheme).bg) }
}

struct PrayerTimelineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaTimeline", provider: Provider()) { TimelineWidgetEntryView(e: $0) }
            .configurationDisplayName("مواقيت اليوم")
            .description("الصلاة القادمة مع العد التنازلي والتاريخ الهجري ومواقيت اليوم")
            .supportedFamilies([.systemMedium])
    }
}

// MARK: - تابع القراءة (small)

struct ContinueView: View {
    let e: SakinaEntry
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let c = Palette.of(scheme)
        VStack(alignment: .leading, spacing: 4) {
            Text("تابع القراءة").font(.system(size: 11)).foregroundColor(c.muted)
            Spacer()
            Text(e.continueSurah).font(.custom("Amiri-Bold", size: 22)).foregroundColor(c.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(e.continueSub).font(.system(size: 11)).foregroundColor(c.muted).lineLimit(1)
            ProgressView(value: Double(e.wirdPct), total: 100).accentColor(c.gold).padding(.top, 6)
            Text(e.wirdLabel).font(.system(size: 10)).foregroundColor(c.gold).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .rightToLeft)
        .widgetBackground(c.bg)
    }
}

struct ContinueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaContinue", provider: Provider()) { ContinueView(e: $0) }
            .configurationDisplayName("تابع القراءة").supportedFamilies([.systemSmall])
    }
}

// MARK: - Lock screen (iOS 16+): next prayer with countdown, wird ring, inline line

private var lockFamilies: [WidgetFamily] {
    if #available(iOSApplicationExtension 16.0, *) { return [.accessoryRectangular, .accessoryCircular, .accessoryInline] }
    return []
}

struct LockView: View {
    let e: SakinaEntry
    @Environment(\.widgetFamily) var family
    var body: some View {
        Group {
            if #available(iOSApplicationExtension 16.0, *) {
                switch family {
                case .accessoryCircular:
                    Gauge(value: Double(e.wirdPct), in: 0...100) { Text("ورد") } currentValueLabel: { Text("\(e.wirdPct)") }
                        .gaugeStyle(.accessoryCircularCapacity)
                case .accessoryInline:
                    Text("\(e.next?.name ?? "") · \(e.next?.time ?? "")")
                default:
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.next?.name ?? "—").font(.headline).widgetAccentable()
                        Text(e.next?.time ?? "").font(.system(size: 14, weight: .medium))
                        if let n = e.next { Text(n.at, style: .timer).font(.system(size: 13)) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .rightToLeft)
                }
            }
        }
        .widgetBackground(.clear)
    }
}

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SakinaLock", provider: Provider()) { LockView(e: $0) }
            .configurationDisplayName("مصحف يقين · شاشة القفل")
            .description("الصلاة القادمة وورد اليوم على شاشة القفل")
            .supportedFamilies(lockFamilies)
    }
}

@main
struct SakinaWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrayerTimelineWidget()
        NextPrayerWidget()
        ContinueWidget()
        WirdWidget()
        AyahWidget()
        PrayerDayWidget()
        LockWidget()
    }
}
