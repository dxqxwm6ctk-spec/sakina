import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter/foundation.dart';

import '../services/audio.dart';
import '../services/azkar_audio.dart';
import '../services/files.dart';
import '../services/mushaf_source.dart';
import '../services/tafsir.dart';
import '../services/weakness.dart';
import '../services/notify.dart';
import 'adhan_sound_sheet.dart';
import '../services/prayer.dart';
import '../services/push.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'downloads_screen.dart';
import 'language_screen.dart';
import 'reciters_screen.dart';
import 'today_screen.dart';
import '../l10n/tr.dart';

/// «إعدادات» (screen 10): grouped sections with a gold icon per section,
/// page colours (the last swatch is the dark mode), reading, Hijri adjustment and reminders.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => NeutralTheme(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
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
        Text(tr('لون الصفحة'), style: sans(15, color: t.ink)),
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
          Text(tr('حجم الخط'), style: sans(15, color: t.ink)),
          const Spacer(),
          Text(ar(app.fontSize.round()), style: sans(14, color: t.muted)),
        ]),
        Row(children: [
          Text(tr('أ'), style: amiri(16, color: t.muted)),
          Expanded(
            child: SliderTheme(
              data: sliderTheme(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Slider(min: 18, max: 36, divisions: 18, value: app.fontSize, onChanged: app.setFontSize),
              ),
            ),
          ),
          Text(tr('أ'), style: amiri(26, color: t.muted)),
        ]),
        Text(tr('يُطبَّق على «نص متدفق» و«مع التفسير»؛ صفحات المصحف تتسع للشاشة تلقائياً.'), style: sans(11, color: t.faint)),
      ]),
    );

    final readingMode = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('طريقة القراءة'), style: sans(15, color: t.ink)),
        const SizedBox(height: 10),
        Segmented<ReadingMode>(
          height: 36,
          options: [(ReadingMode.pages, tr('صفحات')), (ReadingMode.flow, tr('نص متدفق')), (ReadingMode.tafsir, tr('مع التفسير'))],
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
            app.hijriOffset == 0 ? tr('دون تعديل') : '${app.hijriOffset > 0 ? '+' : '−'}${ar(app.hijriOffset.abs())} ${app.hijriOffset.abs() == 1 ? tr('يوم') : tr('يومان')}',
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
            Expanded(child: Text(v == 0 ? tr('٠') : '${v > 0 ? '+' : '−'}${ar(v.abs())}', textAlign: TextAlign.center, style: sans(12, color: t.faint))),
        ]),
        const SizedBox(height: 8),
        Text(tr('عدّل التاريخ إذا اختلفت رؤية الهلال في بلدك عن الحساب الفلكي.'), style: sans(11, color: t.faint)),
      ]),
    );

    void about() => showDialog(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: t.bg,
            title: Text(tr('شكر وتقدير'), style: amiri(22, color: t.ink)),
            content: SingleChildScrollView(
              child: Text(
                tr('نص المصحف: مجمع الملك فهد لطباعة المصحف الشريف (خط حفص).\n') +
                tr('صفحات المصحف وخطوطها: Quran.com (QCF).\n') +
                tr('التلاوات: EveryAyah وmp3quran.\n') +
                tr('التفسير: التفسير الميسّر وغيره عبر Quran.com.\n') +
                tr('مواقيت الصلاة: مكتبة adhan.\n') +
                tr('المتشابهات وضوابطها: الموسوعة القرآنية quranpedia.net.\n') +
                tr('أصوات الأذان من Wikimedia Commons: أذان المغرب في المسجد الحرام (3omar Faruq، CC BY 3.0)، أذان صباح فخري (ملكية عامة)، أذان عاقب عزيز (Atcovi، CC BY-SA 4.0)، بعد قصّها وتسوية صوتها.\n\n') +
                tr('جزى الله خيراً كل من أسهم في خدمة كتابه.'),
                style: sans(13, color: t.body2, height: 2),
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('حسناً'), style: sans(14, color: t.accent)))],
          ),
        );

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Row(children: [
          Expanded(child: Text(tr('إعدادات'), style: amiri(34, color: t.ink, height: 1.3))),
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
        section(Icons.palette_outlined, tr('عام'), [
          RowTile(
            label: tr('اللغة'),
            value: app.lang == 'en' ? 'English' : 'العربية',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LanguageScreen())),
          ),
          swatches,
          fontSlider,
          readingMode,
        ]),
        section(Icons.menu_book_outlined, tr('القراءة'), [
          RowTile(
            label: tr('الوضع الليلي التلقائي'),
            sub: tr('حسب إعداد الجهاز'),
            trailing: SkSwitch(value: app.appearance == Appearance.auto, onChanged: (v) => app.setAppearance(v ? Appearance.auto : Appearance.paper)),
          ),
          RowTile(label: tr('تثبيت الشاشة أثناء القراءة'), trailing: SkSwitch(value: app.keepAwake, onChanged: app.setKeepAwake)),
          RowTile(label: tr('إظهار الساعة'), sub: tr('شريط الحالة أعلى صفحة المصحف'), trailing: SkSwitch(value: app.showClock, onChanged: app.setShowClock)),
          RowTile(
            label: tr('خريطة الضعف'),
            sub: tr('تلوين خفيف للآيات التي أخطأت فيها بالتسميع، يخفّ مع كل تسميع صحيح'),
            trailing: SkSwitch(value: app.showWeak, onChanged: app.setShowWeak),
          ),
          if (!Weakness.I.isEmpty)
            RowTile(
              label: tr('مسح خريطة الضعف'),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    content: Text(tr('تُمسح مواضع الضعف المسجّلة من كل التسميعات السابقة.')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
                      TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('مسح'))),
                    ],
                  ),
                );
                if (ok == true) Weakness.I.clear();
              },
            ),
          RowTile(label: tr('الرواية'), value: tr('حفص عن عاصم')),
          RowTile(
            label: tr('القارئ الافتراضي'),
            value: audio.reciter.name,
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())),
          ),
        ]),
        section(Icons.calendar_month_outlined, tr('التعديل اليدوي للتاريخ الهجري'), [hijri]),
        section(Icons.notifications_none_rounded, tr('الإشعارات'), [
          RowTile(
            label: tr('قراءة الكهف كل جمعة'),
            trailing: SkSwitch(value: app.kahfReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('kahf', x))),
          ),
          RowTile(
            label: tr('آية اليوم'),
            sub: tr('كل صباح الساعة ٨'),
            trailing: SkSwitch(value: app.dailyAyahReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('dailyAyah', x))),
          ),
          RowTile(
            label: tr('تذكير الورد'),
            sub: app.wirdReminder ? tr('كل يوم {0} · اضغط للتغيير', [arTime(DateTime(2000, 1, 1, app.wirdTime.hour, app.wirdTime.minute))]) : null,
            onTap: app.wirdReminder ? pickTime : null,
            trailing: SkSwitch(value: app.wirdReminder, onChanged: (v) => toggleNotify(v, app.setWird)),
          ),
          RowTile(label: tr('تنبيهات مواقيت الصلوات'), trailing: SkSwitch(value: app.adhanAlerts, onChanged: (v) => toggleNotify(v, app.setAdhanAlerts))),
          if (app.adhanAlerts) RowTile(label: tr('صوت الأذان'), value: adhanSoundLabel(app), chevron: true, onTap: () => showAdhanSoundSheet(context)),
          if (Push.supported) // Firebase announcements: iOS only
            RowTile(
            label: tr('إشعارات من سَكِينة'),
            sub: tr('تنبيهات المناسبات والتحديثات'),
            trailing: SkSwitch(
              value: app.announcements,
              onChanged: (v) {
                app.setAnnouncements(v);
                Push.setAnnouncements(v);
              },
            ),
          ),
          RowTile(
            label: tr('تذكيرات الأذكار'),
            sub: tr('الصباح بعد الفجر · المساء بعد العصر'),
            trailing: SkSwitch(value: app.adhkarReminder, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('adhkar', x))),
          ),
          RowTile(
            label: tr('فضل القرآن كل يوم'),
            sub: tr('آية أو حديث عن تلاوة القرآن، الساعة ٩ صباحاً'),
            trailing: SkSwitch(value: app.quranDaily, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('quranDaily', x))),
          ),
          RowTile(
            label: tr('تذكيرات ذكية'),
            sub: tr('قرب ختم الجزء · الغياب عن المصحف · أذكار لم تكتمل'),
            trailing: SkSwitch(value: app.smartReminders, onChanged: (v) => toggleNotify(v, (x) => app.setReminder('smart', x))),
          ),
        ]),
        section(Icons.download_outlined, tr('إدارة التحميلات'), [
          const _DownloadsPanel(),
          RowTile(
            label: tr('تحميل التسجيلات عند تشغيلها'),
            sub: tr('التلاوات والأذكار تُحفظ لتعمل دون اتصال'),
            trailing: SkSwitch(value: app.autoDownloadAudio ?? false, onChanged: app.setAutoDownloadAudio),
          ),
          RowTile(
            label: tr('كل التحميلات والحذف'),
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
          ),
        ]),
        section(Icons.favorite_border_rounded, tr('مشاركة'), [
          RowTile(
            label: tr('شارك التطبيق'),
            chevron: true,
            onTap: () => SharePlus.instance.share(ShareParams(text: 'سَكِينة — مصحف هادئ للقراءة والاستماع والحفظ. «أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ»')),
          ),
          RowTile(label: tr('شكر وتقدير'), chevron: true, onTap: about),
          RowTile(label: tr('الإصدار'), value: '1.0.0'),
        ]),
      ]),
    );
  }
}

/// «إدارة التحميلات» in Settings: the Mushaf font, the default reciter, each tafsir
/// book and the adhkar audio, each with what is left and a tap to download or resume.
class _DownloadsPanel extends StatefulWidget {
  const _DownloadsPanel();
  @override
  State<_DownloadsPanel> createState() => _DownloadsPanelState();
}

class _DownloadsPanelState extends State<_DownloadsPanel> {
  final Map<int, int> _tafsir = {};
  int _reciterDone = 0, _reciterId = -1, _mushafBytes = 0, _azkarBytes = 0;
  bool _azkarBusy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final audio = AudioService.I;
    final rid = audio.reciter.id;
    final done = await audio.downloadedCount(rid);
    final m = await Files.usage('mushaf'), az = await Files.usage('azkar');
    final taf = <int, int>{for (final b in tafsirBooks) b.id: await TafsirService.I.downloadedSurahs(b.id)};
    if (!mounted) return;
    setState(() {
      _reciterId = rid;
      _reciterDone = done;
      _mushafBytes = m;
      _azkarBytes = az;
      _tafsir
        ..clear()
        ..addAll(taf);
    });
  }

  Widget _row({required String label, required String sub, required double? progress, required bool done, required bool busy, VoidCallback? onTap}) {
    final t = context.sk;
    return InkWell(
      onTap: done || busy || kIsWeb ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: sans(15, color: t.ink)),
                const SizedBox(height: 2),
                Text(sub, style: sans(12, color: done ? t.accent : t.muted)),
              ]),
            ),
            if (busy)
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, value: progress, color: t.gold))
            else
              Icon(done ? Icons.download_done_rounded : Icons.download_rounded, size: 22, color: done ? t.accent : t.gold),
          ]),
          if (progress != null && !done) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: progress, minHeight: 3, backgroundColor: t.line, valueColor: AlwaysStoppedAnimation(t.gold)),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final audio = context.watch<AudioService>();
    final taf = context.watch<TafsirService>();
    final reciter = audio.reciter;
    if (reciter.id != _reciterId && _reciterId != -1) _refresh();
    final rd = audio.downloads[reciter.id];
    final reciterBusy = rd != null && rd.running;
    final reciterDone = !reciterBusy && _reciterDone >= reciter.total;

    return Column(children: [
      // Mushaf page fonts
      ListenableBuilder(
        listenable: MushafSource.I,
        builder: (context, _) {
          final src = MushafSource.I;
          final left = 604 - src.downloaded;
          return _row(
            label: tr('خط المصحف (مجمع الملك فهد)'),
            sub: src.bundled
                ? tr('مضمّن في التطبيق · لا يحتاج تحميلاً')
                : src.complete
                ? tr('مكتمل · {0}', [formatBytes(_mushafBytes)])
                : src.downloading
                    ? tr('يُحمَّل… {0} من ٦٠٤ · باقي {1} صفحة', [ar(src.downloaded), ar(left)])
                    : tr('{0} · باقي {1} صفحة، اضغط للمتابعة', [src.downloadError ?? tr('متوقف'), ar(left)]),
            progress: src.downloaded / 604,
            done: src.complete,
            busy: src.downloading,
            onTap: () => src.ensureDownloaded(around: app.page).then((_) => _refresh()),
          );
        },
      ),
      Divider(height: 1, color: t.lineSoft),
      // Default reciter
      _row(
        label: tr('تلاوات {0}', [reciter.name]),
        sub: reciterBusy
            ? tr('يُحمَّل… {0} من {1} · باقي {2} سورة', [ar(rd.done), ar(rd.total), ar(rd.total - rd.done)])
            : reciterDone
                ? tr('مكتمل · {0} سورة', [ar(reciter.total)])
                : tr('{0} من {1} سورة · باقي {2}', [ar(_reciterDone), ar(reciter.total), ar(reciter.total - _reciterDone)]),
        progress: reciterBusy ? rd.progress : _reciterDone / reciter.total,
        done: reciterDone,
        busy: reciterBusy,
        onTap: () => audio.downloadReciter(reciter.id).then((_) => _refresh()),
      ),
      Divider(height: 1, color: t.lineSoft),
      RowTile(
        label: tr('قارئ آخر'),
        sub: tr('اختر القارئ وحمّل تلاواته'),
        chevron: true,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecitersScreen())).then((_) => _refresh()),
      ),
      // Tafsir books
      for (final b in tafsirBooks) ...[
        Divider(height: 1, color: t.lineSoft),
        Builder(builder: (context) {
          final busy = taf.downloading == b.id;
          final n = busy ? taf.progress : (_tafsir[b.id] ?? 0);
          return _row(
            label: tr('تفسير {0}', [b.name]),
            sub: n >= 114 && !busy
                ? tr('مكتمل للقراءة دون اتصال')
                : busy
                    ? tr('يُحمَّل… {0} من ١١٤ · باقي {1} سورة', [ar(n), ar(114 - n)])
                    : tr('{0} من ١١٤ سورة · باقي {1}', [ar(n), ar(114 - n)]),
            progress: n / 114,
            done: n >= 114 && !busy,
            busy: busy,
            onTap: taf.downloading != 0 ? null : () => taf.download(b.id).then((_) => _refresh()),
          );
        }),
      ],
      Divider(height: 1, color: t.lineSoft),
      // Adhkar audio
      _row(
        label: tr('الأذكار الصوتية'),
        sub: _azkarBusy ? tr('يُحمَّل…') : (_azkarBytes > 100000 ? tr('مكتمل · {0}', [formatBytes(_azkarBytes)]) : tr('الصباح والمساء والنوم والصلاة · غير محمّلة')),
        progress: null,
        done: _azkarBytes > 100000 && !_azkarBusy,
        busy: _azkarBusy,
        onTap: () async {
          setState(() => _azkarBusy = true);
          try {
            await AzkarAudio.downloadMain();
          } catch (_) {
            if (context.mounted) toast(context, tr('تعذّر التحميل. أعد المحاولة عند توفر الاتصال.'));
          }
          if (mounted) setState(() => _azkarBusy = false);
          _refresh();
        },
      ),
      Divider(height: 1, color: t.lineSoft),
    ]);
  }
}
