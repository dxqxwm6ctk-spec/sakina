import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/audio.dart';
import '../services/notify.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'downloads_screen.dart';
import 'reciters_screen.dart';

/// «الإعدادات» (screen 10).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.read<PrayerService>();
    final audio = context.watch<AudioService>();

    Widget look(Appearance a, String label, Color bg, Color border, Color ink) {
      final on = app.appearance == a;
      return Expanded(
        child: GestureDetector(
          onTap: () => app.setAppearance(a),
          child: Column(children: [
            Container(
              height: 78,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? t.accent : border, width: on ? 2 : 1)),
              child: Text('بِسْمِ', style: TextStyle(fontFamily: kAmiriQuran, fontSize: 20, color: ink)),
            ),
            const SizedBox(height: 8),
            Text(label, style: sans(12, color: on ? t.ink : t.muted)),
          ]),
        ),
      );
    }

    Future<void> pickTime() async {
      final tt = await showTimePicker(context: context, initialTime: app.wirdTime);
      if (tt != null) {
        app.setWird(true, tt);
        await Notify.reschedule(app, prayer);
      }
    }

    Future<void> toggleNotify(bool v, void Function(bool) set) async {
      if (v) await Notify.requestPermission();
      set(v);
      await Notify.reschedule(app, prayer);
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        const PageTitle('الإعدادات'),
        const SizedBox(height: 20),
        Text('مظهر المصحف', style: sans(12, color: t.faint)),
        const SizedBox(height: 10),
        Row(children: [
          look(Appearance.paper, 'ورقي', const Color(0xFFF6F2EA), const Color(0xFFD6CDBA), const Color(0xFF1E2420)),
          const SizedBox(width: 10),
          look(Appearance.day, 'نهاري', const Color(0xFFFFFFFF), const Color(0xFFD6CDBA), const Color(0xFF1E2420)),
          const SizedBox(width: 10),
          look(Appearance.night, 'ليلي ذهبي', const Color(0xFF0C0B09), const Color(0xFF9C7B45), const Color(0xFFEFE9DC)),
        ]),
        const SizedBox(height: 10),
        GroupCard(children: [
          RowTile(
            label: 'تلقائي حسب إعداد الجهاز',
            trailing: SkSwitch(value: app.appearance == Appearance.auto, onChanged: (v) => app.setAppearance(v ? Appearance.auto : Appearance.paper)),
          ),
        ]),
        const SizedBox(height: 20),
        GroupCard(children: [
          const RowTile(label: 'الرواية', value: 'حفص عن عاصم'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('طريقة القراءة', style: sans(15, color: t.ink)),
              const SizedBox(height: 10),
              Segmented<ReadingMode>(
                height: 36,
                options: const [(ReadingMode.pages, 'صفحات'), (ReadingMode.flow, 'نص متدفق'), (ReadingMode.tafsir, 'مع التفسير')],
                value: app.readingMode,
                onChanged: app.setReadingMode,
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(children: [
              Row(children: [
                Text('حجم الخط', style: sans(15, color: t.ink)),
                const Spacer(),
                Text(ar(app.fontSize.round()), style: sans(14, color: t.muted)),
              ]),
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 3,
                  activeTrackColor: t.accent,
                  inactiveTrackColor: t.line,
                  thumbColor: t.card,
                  overlayShape: SliderComponentShape.noOverlay,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9, elevation: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Slider(min: 18, max: 36, divisions: 18, value: app.fontSize, onChanged: app.setFontSize),
                ),
              ),
              Text('يُطبَّق على «نص متدفق» و«مع التفسير»؛ صفحات المصحف تتسع للشاشة تلقائياً.', style: sans(11, color: t.faint)),
              const SizedBox(height: 8),
            ]),
          ),
          RowTile(label: 'تثبيت الشاشة أثناء القراءة', trailing: SkSwitch(value: app.keepAwake, onChanged: app.setKeepAwake)),
        ]),
        const SizedBox(height: 20),
        GroupCard(children: [
          RowTile(
            label: 'القارئ الافتراضي',
            value: audio.reciter.name,
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())),
          ),
          RowTile(
            label: 'التحميلات',
            value: 'المصحف · التفسير · التلاوات',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
          ),
          RowTile(
            label: 'تذكير الورد',
            sub: app.wirdReminder ? 'كل يوم ${arTime(DateTime(2000, 1, 1, app.wirdTime.hour, app.wirdTime.minute))} · اضغط للتغيير' : null,
            onTap: app.wirdReminder ? pickTime : null,
            trailing: SkSwitch(value: app.wirdReminder, onChanged: (v) => toggleNotify(v, app.setWird)),
          ),
          RowTile(label: 'تنبيه الأذان', trailing: SkSwitch(value: app.adhanAlerts, onChanged: (v) => toggleNotify(v, app.setAdhanAlerts))),
        ]),
      ]),
    );
  }
}
