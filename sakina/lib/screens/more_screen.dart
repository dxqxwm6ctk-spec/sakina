import 'prayer_month_screen.dart';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import 'azkar_screen.dart';
import 'bookmarks_screen.dart';
import 'downloads_screen.dart';
import 'khatma_screen.dart';
import 'listen_screen.dart';
import 'prayer_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'tasbeeh_screen.dart';
import 'widgets_screen.dart';

/// «المزيد» (screen 11).
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.watch<AppState>();
    final prayer = context.watch<PrayerService>();
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

    Widget group(String title, List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: sans(12, color: t.faint)),
          const SizedBox(height: 8),
          GroupCard(filled: true, children: rows),
        ]);

    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(22, 12, 22, 110), children: [
        Text('المزيد', style: amiri(28, color: t.ink, height: 1.3)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: const Color(0xFF0C0B09), borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: const Crescent(size: 28, color: Color(0xFFC9A038)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('سَكِينة', style: amiri(21, color: t.ink, height: 1.3)),
                Text('نسخ العلامات والختمة ونقلها بين أجهزتك', style: sans(12, color: t.muted)),
              ]),
            ),
            GestureDetector(
              onTap: () => showModalBottomSheet(context: context, backgroundColor: t.bg, builder: (_) => const BackupSheet()),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(18)),
                child: Text('تفعيل', style: sans(12, color: t.onAccent)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        group('القراءة', [
          RowTile(height: 44, label: 'العلامات والمحفوظات', value: ar(app.bookmarks.length + app.favorites.length + app.notes.length), chevron: true, onTap: () => push(const BookmarksScreen())),
          RowTile(height: 44, label: 'البحث في القرآن', chevron: true, onTap: () => push(const SearchScreen())),
          RowTile(height: 44, label: 'الختمة والورد', value: '${ar((app.khatmaProgress * 100).floor())}٪', chevron: true, onTap: () => push(const KhatmaScreen())),
          RowTile(height: 44, label: 'الاستماع والتلاوة', chevron: true, onTap: () => push(const ListenScreen())),
        ]),
        const SizedBox(height: 12),
        group('العبادة', [
          RowTile(height: 44, label: 'أوقات الصلاة', value: prayer.cityLabel, chevron: true, onTap: () => push(const PrayerScreen())),
          RowTile(height: 44, label: 'اتجاه القبلة', chevron: true, onTap: () => push(const PrayerScreen())),
          RowTile(height: 44, label: 'جدول مواقيت الشهر', chevron: true, onTap: () => push(const PrayerMonthScreen())),
          RowTile(height: 44, label: 'الأذكار', chevron: true, onTap: () => push(const AzkarScreen())),
          RowTile(height: 44, label: 'المسبحة', chevron: true, onTap: () => push(const TasbeehScreen())),
          RowTile(height: 44, label: 'التحميلات', chevron: true, onTap: () => push(const DownloadsScreen())),
          RowTile(height: 44, label: 'أدوات الشاشة الرئيسية', chevron: true, onTap: () => push(const WidgetsScreen())),
        ]),
        const SizedBox(height: 12),
        group('التطبيق', [
          RowTile(height: 44, label: 'الإعدادات', chevron: true, onTap: () => push(const SettingsScreen())),
          RowTile(height: 44, label: 'الوضع الداكن', trailing: SkSwitch(value: t.dark, onChanged: (v) => app.setAppearance(v ? Appearance.night : Appearance.paper))),
          RowTile(height: 44, label: 'إعادة شاشة البداية', chevron: true, onTap: () => context.read<ShellController>().replaySplash()),
          RowTile(
            height: 44,
            label: 'شارك سَكينة',
            chevron: true,
            onTap: () => SharePlus.instance.share(ShareParams(text: 'سَكِينة — مصحف · تلاوة · حفظ\nمصحف المدينة بصفحاته الـ٦٠٤، مع التلاوة والتفسير وخطط الحفظ.')),
          ),
          RowTile(height: 44, label: 'عن التطبيق', value: '١٫٠', chevron: true, onTap: () => _about(context)),
        ]),
      ]),
    );
  }

  void _about(BuildContext context) {
    final t = context.sk;
    showAboutDialog(
      context: context,
      applicationName: 'سَكِينة',
      applicationVersion: '١٫٠',
      applicationIcon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: const Color(0xFF0C0B09), borderRadius: BorderRadius.circular(12)),
        alignment: Alignment.center,
        child: const Crescent(size: 28, color: Color(0xFFC9A038)),
      ),
      children: [
        Text(
          'نص المصحف وبيانات صفحاته وخط الحفص العثماني من مجمع الملك فهد لطباعة المصحف الشريف. '
          'خطوط صفحات المصحف (QCF) وبيانات الأسطر والتلاوات والتفاسير من Quran.com. '
          'الأذكار من «حصن المسلم».',
          style: sans(13, color: t.body2, height: 1.8),
        ),
      ],
    );
  }
}

/// Backup / transfer of personal data (bookmarks, notes, khatma, hifz, settings).
class BackupSheet extends StatelessWidget {
  const BackupSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final app = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 34),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('نسخ بياناتك ونقلها', style: amiri(22, color: t.ink)),
        const SizedBox(height: 6),
        Text('صدّر العلامات والملاحظات والختمة وخطة الحفظ في ملف، ثم استوردها على جهازك الآخر.', style: sans(13, color: t.muted, height: 1.8)),
        const SizedBox(height: 18),
        PrimaryButton('تصدير نسخة', height: 48, radius: 14, fontSize: 14, onTap: () {
          final data = utf8.encode(app.exportBackup());
          SharePlus.instance.share(ShareParams(files: [XFile.fromData(data, mimeType: 'application/json', name: 'sakina-backup.json')]));
        }),
        const SizedBox(height: 10),
        PrimaryButton('استيراد من الحافظة', filled: false, height: 48, radius: 14, fontSize: 14, onTap: () async {
          final clip = await Clipboard.getData('text/plain');
          try {
            await app.importBackup(clip?.text ?? '');
            if (context.mounted) {
              Navigator.pop(context);
              toast(context, 'تم استيراد بياناتك');
            }
          } catch (_) {
            if (context.mounted) toast(context, 'انسخ محتوى ملف النسخة أولاً ثم أعد المحاولة');
          }
        }),
      ]),
    );
  }
}
