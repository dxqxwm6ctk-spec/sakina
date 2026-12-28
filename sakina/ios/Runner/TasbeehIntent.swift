import AppIntents
import AudioToolbox

/// «تسبيحة»: counts one tasbeeh without opening the app. The user assigns it to
/// Back Tap (Settings › Accessibility › Touch), the Action button or Siri through
/// the Shortcuts app. The count only ever grows; the app adds what is new to it
/// (lib/services/tasbeeh_remote.dart).
@available(iOS 16.0, *)
struct TasbeehIntent: AppIntent {
    static var title: LocalizedStringResource = "تسبيحة"
    static var description = IntentDescription("يعدّ تسبيحة واحدة في مسبحة مصحف يقين دون فتح التطبيق.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @MainActor
    func perform() async throws -> some IntentResult {
        let store = UserDefaults(suiteName: "group.app.alhasan.sakina")
        store?.set((store?.integer(forKey: "tasbeeh_tap_total") ?? 0) + 1, forKey: "tasbeeh_tap_total")
        AudioServicesPlaySystemSound(1519) // a light tap, where the system allows it
        return .result()
    }
}

@available(iOS 16.0, *)
struct SakinaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TasbeehIntent(), phrases: ["تسبيحة في \(.applicationName)", "Tasbeeh in \(.applicationName)"])
    }
}
