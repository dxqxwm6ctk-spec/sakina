import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/azkar.dart';
import 'data/mutashabihat.dart';
import 'data/quran.dart';
import 'features/dhikr_bank/state/dhikr_bank_state.dart';
import 'screens/onboarding.dart';
import 'screens/shell.dart';
import 'screens/splash.dart';
import 'services/audio.dart';
import 'services/mushaf_source.dart';
import 'services/notify.dart';
import 'services/prayer.dart';
import 'services/tafsir.dart';
import 'services/tasbeeh_remote.dart';
import 'services/widgets_sync.dart';
import 'state/app_state.dart';
import 'state/hifz_state.dart';
import 'state/wird_state.dart';
import 'state/worship_state.dart';
import 'services/push.dart';
import 'theme/tokens.dart';
import 'l10n/tr.dart';
import 'services/recitation_follow.dart';
import 'util/platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (isDesktop) {
    // Windows has no native just_audio or sqflite: play through libmpv and open SQLite over FFI.
    JustAudioMediaKit.ensureInitialized(windows: true, linux: false, macOS: false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await initPrefs();
  await Future.wait([Quran.load(), Azkar.load(), TafsirService.I.preload()]);
  Mutashabihat.load().ignore(); // ready for the ayah sheet's «متشابهات»
  await MushafSource.I.loadBundled();
  if (!kIsWeb && !isDesktop) {
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'app.sakina.audio',
        androidNotificationChannelName: tr('التلاوة'),
        androidNotificationOngoing: true,
      );
    } catch (e) {
      debugPrint('audio background unavailable: $e');
    }
  }
  Notify.init().ignore();
  runApp(const SakinaApp());
}

class SakinaApp extends StatefulWidget {
  const SakinaApp({super.key});
  @override
  State<SakinaApp> createState() => _SakinaAppState();
}

class _SakinaAppState extends State<SakinaApp> with WidgetsBindingObserver {
  final app = AppState();
  late final prayer = PrayerService(app);
  final shell = ShellController();
  final hifz = HifzState();
  late final wird = WirdState(app);
  final worship = WorshipState();
  Timer? _widgetsTimer;
  final dhikrBank = DhikrBankState();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioService.I.init(app);
    // Tasbeeh counted with the phone locked joins the bank once it has loaded.
    dhikrBank.init().whenComplete(() => TasbeehRemote.I.init(worship, dhikrBank)).ignore();
    // Keep scheduled notifications and home-screen widgets in step with settings.
    Notify.reschedule(app, prayer).ignore();
    Push.init(announcements: app.announcements).ignore();
    // First launch: fetch the King Fahd Complex page fonts once and keep them on the device.
    // The page the reader left off on: its run of fonts unpacks before the Mushaf opens.
    MushafSource.I.ensureFont(app.page).ignore();
    WidgetsBinding.instance.addPostFrameCallback((_) => MushafSource.I.ensureDownloaded(around: app.page).ignore());
    WidgetsSync.update(app, prayer, force: true).ignore();
    // Home-screen widgets follow the app a few seconds after it settles (not on every page turn).
    app.addListener(() {
      _widgetsTimer?.cancel();
      _widgetsTimer = Timer(const Duration(seconds: 4), () => WidgetsSync.update(app, prayer).ignore());
    });
  }

  // Smart reminders depend on the page reached and the adhkar done, so they are
  // worked out again whenever the app is opened or sent to the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) TasbeehRemote.I.sync().ignore();
    if (state == AppLifecycleState.paused || state == AppLifecycleState.resumed) {
      Notify.reschedule(app, prayer).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: app),
        ChangeNotifierProvider.value(value: prayer),
        ChangeNotifierProvider.value(value: shell),
        ChangeNotifierProvider.value(value: hifz),
        ChangeNotifierProvider.value(value: wird),
        ChangeNotifierProvider.value(value: worship),
        ChangeNotifierProvider.value(value: MushafSource.I),
        ChangeNotifierProvider.value(value: RecitationFollow.I),
        ChangeNotifierProvider.value(value: dhikrBank),
        ChangeNotifierProvider.value(value: AudioService.I),
        ChangeNotifierProvider.value(value: TafsirService.I),
      ],
      child: Consumer<AppState>(
        builder: (context, a, _) => MaterialApp(
          key: ValueKey(a.lang), // rebuild every screen in the new language
          title: tr('مصحف يقين'),
          debugShowCheckedModeBanner: false,
          locale: Locale(a.lang),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildTheme(Sk.light.withPage(pageTints[a.pageTint.clamp(0, pageTints.length - 1)])),
          darkTheme: buildTheme(Sk.darkGold),
          themeMode: a.themeMode,
          home: const RootGate(),
        ),
      ),
    );
  }
}

/// Splash (animated) → first-run setup → app.
class RootGate extends StatefulWidget {
  const RootGate({super.key});
  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  // Static: a language change rebuilds the app, but the splash plays once per launch.
  static bool _splashDone = false;
  bool splash = !_splashDone;
  late int _tick = context.read<ShellController>().splashTick;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final tick = context.select<ShellController, int>((s) => s.splashTick);
    if (tick != _tick) {
      _tick = tick;
      splash = true;
    }
    return Stack(children: [
      Positioned.fill(child: app.onboarded ? const Shell() : const Onboarding()),
      if (splash) Positioned.fill(child: SplashScreen(key: ValueKey(_tick), onDone: () => setState(() {
                splash = false;
                _splashDone = true;
              }))),
    ]);
  }
}
