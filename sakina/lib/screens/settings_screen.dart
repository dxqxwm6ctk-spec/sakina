import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/audio.dart';
import '../services/notify.dart';
import '../services/prayer.dart';
import '../services/push.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'downloads_screen.dart';
import 'reciters_screen.dart';
import 'today_screen.dart';

/// «إعدادات» (screen 10): grouped sections with a gold icon per section,
/// page colours (the last swatch is the dark mode), reading, Hijri adjustment and reminders.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.read<PrayerService>();
    final audio = context.watch<AudioService>();
    final dark = app.appearance == Appearance.night;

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

    Widget section(IconData icon, String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10, right: 4),
              child: Row(children: [
                Icon(icon, size: 18, color: t.gold),
                const SizedBox(width: 8),
                Text(title, style: sans(14, w: FontWeight.w600, color: t.ink)),
              ]),
            ),
            GroupCard(filled: true, children: children),
          ]),
        );

    SliderThemeData sliderTheme() => SliderThemeData(
          trackHeight: 3,
          activeTrackColor: t.gold,
          inactiveTrackColor: t.line,
          thumbColor: t.card,
          overlayShape: SliderComponentShape.noOverlay,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 2),
          tickMarkShape: SliderTickMarkShape.noTickMark,
        );

    // Page colours: five paper tints, then black (= the dark mode).
    final swatches = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('لون الصفحة', style: sans(15, color: t.ink)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i <= pageTints.length; i++)
            Builder(builder: (_) {
              final isDark = i == pageTints.length;
              final on = isDark ? dark : (!dark && app.appearance != Appearance.auto && app.pageTint == i);
              return GestureDetector(
                onTap: () => app.setPageTint(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? t.gold : Colors.transparent, width: 2)),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF0C0B09) : pageTints[i],
                      border: Border.all(color: t.line),
                    ),
                    child: on ? Icon(Icons.check_rounded, size: 18, color: isDark ? const Color(0xFFD9B26F) : t.gold) : null,
                  ),
                ),
              );
            }),
        ]),
      ]),
    );

    final fontSlider = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('حجم الخط', style: sans(15, color: t.ink)),
          const Spacer(),
          Text(ar(app.fontSize.round()), style: sans(14, color: t.muted)),
        ]),
        Row(children: [
          Text('أ', style: amiri(16, color: t.muted)),
          Expanded(
            child: SliderTheme(
              data: sliderTheme(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Slider(min: 18, max: 36, divisions: 18, value: app.fontSize, onChanged: app.setFontSize),
              ),
            ),
          ),
          Text('أ', style: amiri(26, color: t.muted)),
        ]),
        Text('يُطبَّق على «نص متدفق» و«مع التفسير»؛ صفحات المصحف تتسع للشاشة تلقائياً.', style: sans(11, color: t.faint)),
      ]),
    );

    final readingMode = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
    );

    final hijri = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Text(hijriToday(), style: amiri(22, color: t.ink))),
        const SizedBox(height: 4),
        Center(
          child: Text(
            app.hijriOffset == 0 ? 'دون تعديل' : '${app.hijriOffset > 0 ? '+' : '−'}${ar(app.hijriOffset.abs())} ${app.hijriOffset.abs() == 1 ? 'يوم' : 'يومان'}',
            style: sans(12, color: t.muted),
          ),
        ),
        SliderTheme(
          data: sliderTheme().copyWith(activeTrackColor: t.line), // centred: no fill from one end
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Slider(min: -2, max: 2, divisions: 4, value: app.hijriOffset.toDouble(), onChanged: (v) => app.setHijriOffset(v.round())),
          ),
        ),
        Row(children: [
          for (final v in [-2, -1, 0, 1, 2])
            Expanded(child: Text(v == 0 ? '٠' : '${v > 0 ? '+' : '−'}${ar(v.abs())}', textAlign: TextAlign.center, style: sans(12, color: t.faint))),
        ]),
        const SizedBox(height: 8),
        Text('عدّل التاريخ إذا اختلفت رؤية الهلال في بلدك عن الحساب الفلكي.', style: sans(11, color: t.faint)),
      ]),
    );

    void about() => showDialog(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: t.bg,
            title: Text('شكر وتقدير', style: amiri(22, color: t.ink)),
            content: SingleChildScrollView(
              child: Text(
                'نص المصحف: مجمع الملك فهد لطباعة المصحف الشريف (خط حفص).\n'
                'صفحات المصحف وخطوطها: Quran.com (QCF).\n'
                'التلاوات: EveryAyah وmp3quran.\n'
                'التفسير: التفسير الميسّر وغيره عبر Quran.com.\n'
                'مواقيت الصلاة: مكتبة adhan.\n\n'
                'جزى الله خيراً كل من أسهم في خدمة كتابه.',
                style: sans(13, color: t.body2, height: 2),
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text('حسناً', style: sans(14, color: t.accent)))],
          ),
        );

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Row(children: [
          Expanded(child: Text('إعدادات', style: amiri(34, color: t.ink, height: 1.3))),
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: t.soft, border: Border.all(color: t.line)),
              child: Icon(Icons.close_rounded, size: 20, color: t.ink),
            ),
          ),
        ]),
        section(Icons.palette_outlined, 'عام', [swatches, fontSlider, readingMode]),
        section(Icons.menu_book_outlined, 'القراءة', [
          RowTile(
            label: 'الوضع الليلي التلقائي',
            sub: 'حسب إعداد الجهاز',
            trailing: SkSwitch(value: app.appearance == Appearance.auto, onChanged: (v) => app.setAppearance(v ? Appearance.auto : Appearance.paper)),
          ),
          RowTile(label: 'تثبيت الشاشة أثناء القراءة', trailing: SkSwitch(value: app.keepAwake, onChanged: app.setKeepAwake)),
          RowTile(label: 'إظهار الساعة', sub: 'شريط الحالة أعلى صفحة المصحف', trailing: SkSwitch(value: app.showClock, onChanged: app.setShowClock)),
          const RowTile(label: 'الرواية', value: 'حفص عن عاصم'),
          RowTile(
            label: 'القارئ الافتراضي',
            value: audio.reciter.name,
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())),
          ),
        ]),
        section(Icons.calendar_month_outlined, 'التعديل اليدوي للتاريخ الهجري', [hijri]),
        section(Icons.notifications_none_rounded, 'الإشعارات', [
          RowTile(
            label: 'قراءة الكهف كل جمعة',
            trailing: SkSwitch(value: app.kahfReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('kahf', x))),
          ),
          RowTile(
            label: 'آية اليوم',
            sub: 'كل صباح الساعة ٨',
            trailing: SkSwitch(value: app.dailyAyahReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('dailyAyah', x))),
          ),
          RowTile(
            label: 'تذكير الورد',
            sub: app.wirdReminder ? 'كل يوم ${arTime(DateTime(2000, 1, 1, app.wirdTime.hour, app.wirdTime.minute))} · اضغط للتغيير' : null,
            onTap: app.wirdReminder ? pickTime : null,
            trailing: SkSwitch(value: app.wirdReminder, onChanged: (v) => toggleNotify(v, app.setWird)),
          ),
          RowTile(label: 'تنبيهات مواقيت الصلوات', trailing: SkSwitch(value: app.adhanAlerts, onChanged: (v) => toggleNotify(v, app.setAdhanAlerts))),
          if (Push.supported) // Firebase announcements: iOS only
            RowTile(
            label: 'إشعارات من سَكِينة',
            sub: 'تنبيهات المناسبات والتحديثات',
            trailing: SkSwitch(
              value: app.announcements,
              onChanged: (v) {
                app.setAnnouncements(v);
                Push.setAnnouncements(v);
              },
            ),
          ),
          RowTile(
            label: 'تذكيرات الأذكار',
            sub: 'الصباح بعد الفجر · المساء بعد العصر',
            trailing: SkSwitch(value: app.adhkarReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('adhkar', x))),
          ),
        ]),
        section(Icons.download_outlined, 'إدارة التحميلات', [
          RowTile(
            label: 'تحميل التسجيلات عند تشغيلها',
            sub: 'التلاوات والأذكار تُحفظ لتعمل دون اتصال',
            trailing: SkSwitch(value: app.autoDownloadAudio ?? false, onChanged: app.setAutoDownloadAudio),
          ),
          RowTile(
            label: 'التحميلات',
            value: 'المصحف · التفسير · التلاوات',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
          ),
        ]),
        section(Icons.favorite_border_rounded, 'مشاركة', [
          RowTile(
            label: 'شارك التطبيق',
            chevron: true,
            onTap: () => SharePlus.instance.share(ShareParams(text: 'سَكِينة — مصحف هادئ للقراءة والاستماع والحفظ. «أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ»')),
          ),
          RowTile(label: 'شكر وتقدير', chevron: true, onTap: about),
          const RowTile(label: 'الإصدار', value: '1.0.0'),
        ]),
      ]),
    );
  }
}
