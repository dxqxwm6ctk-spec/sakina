import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:hijri/hijri_calendar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';

/// One day of the table.
class _Day {
  _Day(this.date, this.hDay, this.times);
  final DateTime date;
  final int hDay;
  final List<DateTime> times; // fajr, sunrise, dhuhr, asr, maghrib, isha
}

final _cols = [tr('الفجر'), tr('الشروق'), tr('الظهر'), tr('العصر'), tr('المغرب'), tr('العشاء')];

/// «جدول مواقيت الصلاة الشهري»: a Hijri month of prayer times, with share, PDF and print.
class PrayerMonthScreen extends StatefulWidget {
  const PrayerMonthScreen({super.key});
  @override
  State<PrayerMonthScreen> createState() => _PrayerMonthScreenState();
}

class _PrayerMonthScreenState extends State<PrayerMonthScreen> {
  late DateTime first = _monthStart(DateTime.now());
  final _scroll = ScrollController();
  bool busy = false;
  static const _rowH = 56.0;

  HijriCalendar _h(DateTime d) {
    HijriCalendar.setLocal('ar');
    return HijriCalendar.fromDate(d.add(Duration(days: _offsetSafe)));
  }

  int _offsetSafe = 0;

  DateTime _monthStart(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: _h(day).hDay - 1));
  }

  List<_Day> _days(PrayerService prayer) {
    final m = _h(first).hMonth;
    final out = <_Day>[];
    for (var d = first; _h(d).hMonth == m; d = DateTime(d.year, d.month, d.day + 1)) {
      final s = prayer.slotsOn(d);
      out.add(_Day(d, _h(d).hDay, [for (final k in ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha']) s.firstWhere((x) => x.key == k).time]));
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _offsetSafe = context.read<AppState>().hijriOffset;
    first = _monthStart(DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  void _scrollToToday() {
    if (!_scroll.hasClients) return;
    final now = DateTime.now();
    final i = DateTime(now.year, now.month, now.day).difference(first).inDays;
    if (i < 0 || i > 30) return;
    _scroll.jumpTo((i * _rowH - 120).clamp(0, _scroll.position.maxScrollExtent));
  }

  void _shift(int dir) {
    setState(() {
      first = dir > 0 ? _monthStart(first.add(const Duration(days: 31))) : _monthStart(first.subtract(const Duration(days: 1)));
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  String _gregRange(List<_Day> days) {
    String f(DateTime d) => '${ar(d.day)} ${_gMonths[d.month - 1]} ${ar(d.year)}';
    return '${f(days.first.date)} – ${f(days.last.date)}';
  }

  static final _gMonths = [tr('يناير'), tr('فبراير'), tr('مارس'), tr('أبريل'), tr('مايو'), tr('يونيو'), tr('يوليو'), tr('أغسطس'), tr('سبتمبر'), tr('أكتوبر'), tr('نوفمبر'), tr('ديسمبر')];

  // ------------------------------------------------------------ export

  Future<Uint8List?> _renderA4(List<_Day> days, String title, String range, String place) async {
    final key = GlobalKey();
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -3000,
        top: 0,
        child: RepaintBoundary(
          key: key,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: Material(type: MaterialType.transparency, child: Directionality(textDirection: L10n.dir, child: _A4(days: days, title: title, range: range, place: place))),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      await Future.delayed(const Duration(milliseconds: 150));
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 2.5);
      return await pdfFromImage(img);
    } finally {
      entry.remove();
    }
  }

  Future<void> _export(List<_Day> days, String title, String range, String place, {required bool image}) async {
    setState(() => busy = true);
    try {
      if (image) {
        final key = GlobalKey();
        final overlay = Overlay.of(context);
        final entry = OverlayEntry(
          builder: (_) => Positioned(
            left: -3000,
            top: 0,
            child: RepaintBoundary(
              key: key,
              child: MediaQuery(
                data: const MediaQueryData(),
                child: Material(type: MaterialType.transparency, child: Directionality(textDirection: L10n.dir, child: _A4(days: days, title: title, range: range, place: place))),
              ),
            ),
          ),
        );
        overlay.insert(entry);
        try {
          await Future.delayed(const Duration(milliseconds: 150));
          final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final img = await b.toImage(pixelRatio: 2);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          await SharePlus.instance.share(ShareParams(
            files: [XFile.fromData(png!.buffer.asUint8List(), mimeType: 'image/png', name: tr('مواقيت-الصلاة.png'))],
            text: '$title · $place',
          ));
        } finally {
          entry.remove();
        }
      } else {
        final pdf = await _renderA4(days, title, range, place);
        await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(pdf!, mimeType: 'application/pdf', name: tr('مواقيت-الصلاة.pdf'))],
          text: '$title · $place',
        ));
      }
    } catch (_) {
      if (mounted) toast(context, tr('تعذّر تجهيز الجدول'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final prayer = context.watch<PrayerService>();
    final days = _days(prayer);
    final h = _h(first);
    final title = '${hijriMonths[h.hMonth - 1]} ${ar(h.hYear)}';
    final range = _gregRange(days);
    final place = prayer.cityLabel;
    final gold = t.dark ? const Color(0xFFE2B33C) : const Color(0xFFA67C3D);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final headBg = t.dark ? const Color(0xFF2A2A2C) : const Color(0xFFEDEBE6);
    final rowA = t.dark ? const Color(0xFF1C1C1E) : Colors.white;
    final rowB = t.dark ? const Color(0xFF1C1C1E) : const Color(0xFFF7F5F0);
    const dayW = 92.0, hW = 74.0, colW = 82.0;
    final tableW = dayW + hW + colW * _cols.length;

    Widget circle(IconData i, VoidCallback onTap, {bool tinted = false}) => Material(
          color: tinted ? gold.withValues(alpha: .14) : t.ink.withValues(alpha: .08),
          shape: const CircleBorder(),
          child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 52, height: 52, child: Icon(i, color: tinted ? gold : t.ink))),
        );

    return Scaffold(
      backgroundColor: t.dark ? Colors.black : const Color(0xFFF2F2F7),
      body: Directionality(
        textDirection: L10n.dir,
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            SizedBox(
              height: 64,
              child: Stack(fit: StackFit.expand, children: [
                Center(child: Text(tr('جدول مواقيت الصلاة الشهري'), style: sans(19, w: FontWeight.w700, color: gold))),
                PositionedDirectional(
                  start: 14,
                  top: 0,
                  bottom: 0,
                  child: Center(child: circle(Icons.chevron_left_rounded, () => Navigator.maybePop(context))),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(children: [
                circle(Icons.chevron_left_rounded, () => _shift(-1), tinted: true),
                Expanded(
                  child: Column(children: [
                    Text(title, style: sans(19, w: FontWeight.w700, color: t.ink)),
                    const SizedBox(height: 2),
                    Text(range, style: sans(13, color: t.muted)),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.near_me_rounded, size: 18, color: gold),
                      const SizedBox(width: 6),
                      Flexible(child: Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(15, w: FontWeight.w600, color: gold))),
                    ]),
                  ]),
                ),
                circle(Icons.chevron_right_rounded, () => _shift(1), tinted: true),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: _maxD(tableW, MediaQuery.sizeOf(context).width),
                  child: Column(children: [
                    Container(
                      height: 48,
                      color: headBg,
                      child: Row(children: [
                        _cell(tr('اليوم'), dayW, sans(15, color: t.muted)),
                        _cell(tr('هـ/م'), hW, sans(15, color: t.muted)),
                        for (final c in _cols) _cell(c, colW, sans(15, color: t.muted)),
                      ]),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: _scroll,
                        itemExtent: _rowH,
                        padding: EdgeInsets.only(bottom: 90 + MediaQuery.paddingOf(context).bottom),
                        itemCount: days.length,
                        itemBuilder: (_, i) {
                          final d = days[i];
                          final isToday = d.date == today;
                          final fri = d.date.weekday == DateTime.friday;
                          final w = isToday ? FontWeight.w700 : FontWeight.w400;
                          return Container(
                            decoration: BoxDecoration(
                              color: isToday ? gold.withValues(alpha: .2) : (i.isEven ? rowA : rowB),
                              border: Border(
                                bottom: BorderSide(color: t.ink.withValues(alpha: .07)),
                                right: BorderSide(color: isToday ? gold : Colors.transparent, width: 4),
                              ),
                            ),
                            child: Row(children: [
                              _cell(arWeekdaysShort[d.date.weekday - 1], dayW - 4,
                                  sans(17, w: fri || isToday ? FontWeight.w700 : FontWeight.w500, color: fri ? gold : t.ink)),
                              _cell('${d.hDay}/${d.date.day}', hW, TextStyle(fontSize: 16, color: t.muted, fontWeight: w)),
                              for (final x in d.times) _cell(arTime(x, suffix: false), colW, sans(17, w: w, color: t.ink)),
                            ]),
                          );
                        },
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + MediaQuery.paddingOf(context).bottom),
              color: t.dark ? Colors.black : const Color(0xFFF2F2F7),
              child: Row(children: [
                _action(context, Icons.ios_share_rounded, tr('مشاركة'), () => _export(days, tr('جدول مواقيت الصلاة · {0}', [title]), range, place, image: true)),
                const SizedBox(width: 10),
                _action(context, Icons.picture_as_pdf_outlined, 'PDF', () => _export(days, title, range, place, image: false)),
                const SizedBox(width: 10),
                // The share sheet's «Print» prints the PDF.
                _action(context, Icons.print_rounded, tr('طباعة'), () => _export(days, title, range, place, image: false)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _cell(String s, double w, TextStyle st) => SizedBox(width: w, child: Center(child: Text(s, style: st, maxLines: 1)));

  Widget _action(BuildContext context, IconData i, String label, VoidCallback onTap) {
    final t = context.sk;
    return Expanded(
      child: Material(
        color: t.dark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: t.ink.withValues(alpha: .08))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            height: 54,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(i, color: t.ink, size: 22),
              const SizedBox(width: 8),
              Text(label, style: sans(17, w: FontWeight.w600, color: t.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

double _maxD(double a, double b) => a > b ? a : b;

/// The printable page (A4 at 72 dpi; rendered ×2.5).
class _A4 extends StatelessWidget {
  const _A4({required this.days, required this.title, required this.range, required this.place});
  final List<_Day> days;
  final String title, range, place;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD9A62E);
    const ink = Color(0xFF1A1A1A);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rowH = ((842 - 190) / days.length).clamp(14.0, 24.0);
    TextStyle st(double s, {FontWeight w = FontWeight.w400, Color c = ink}) => sans(s, w: w, color: c, height: 1.2);
    Widget cell(String s, TextStyle style, {int flex = 1}) => Expanded(flex: flex, child: Center(child: Text(s, style: style, maxLines: 1)));
    return Container(
      width: 595,
      height: 842,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 20),
      child: Column(children: [
        Text(tr('جدول مواقيت الصلاة الشهري'), style: st(17, w: FontWeight.w700, c: gold)),
        Text(title, style: st(10, c: const Color(0xFF555555))),
        Text(range, style: st(10, c: const Color(0xFF555555))),
        Text(place, style: st(10, c: const Color(0xFF555555))),
        const SizedBox(height: 8),
        Container(
          height: 22,
          color: gold,
          child: Row(children: [
            cell(tr('اليوم'), st(9.5, w: FontWeight.w700, c: Colors.white)),
            cell(tr('هـ/م'), st(9.5, w: FontWeight.w700, c: Colors.white)),
            for (final c in _cols) cell(c, st(9.5, w: FontWeight.w700, c: Colors.white)),
          ]),
        ),
        for (final (i, d) in days.indexed)
          Builder(builder: (_) {
            final isToday = d.date == today;
            final fri = d.date.weekday == DateTime.friday;
            final w = fri || isToday ? FontWeight.w700 : FontWeight.w400;
            return Container(
              height: rowH,
              decoration: BoxDecoration(
                color: isToday ? const Color(0xFFFBF1D6) : (i.isOdd ? const Color(0xFFF5F3EE) : Colors.white),
                border: const Border(bottom: BorderSide(color: Color(0xFFE6E0D2), width: .6)),
              ),
              child: Row(children: [
                cell(arWeekdaysShort[d.date.weekday - 1], st(8.5, w: w)),
                cell('${d.hDay}/${d.date.day}', TextStyle(fontSize: 8.5, fontWeight: w, color: ink)),
                for (final x in d.times) cell(arTime(x, suffix: false), st(8.5, w: w)),
              ]),
            );
          }),
        const Spacer(),
        Text(tr('مصحف يقين'), style: TextStyle(fontFamily: kAmiri, fontSize: 10, fontWeight: FontWeight.w700, color: gold)),
      ]),
    );
  }
}

/// A one-page PDF (A4) holding the image, RGB, Flate-compressed.
Future<Uint8List> pdfFromImage(ui.Image img) async {
  final raw = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final w = img.width, h = img.height;
  final rgb = Uint8List(w * h * 3);
  for (var i = 0, j = 0; i < raw.length; i += 4, j += 3) {
    rgb[j] = raw[i];
    rgb[j + 1] = raw[i + 1];
    rgb[j + 2] = raw[i + 2];
  }
  final data = Uint8List.fromList(ZLibCodec(level: 6).encode(rgb));
  final out = BytesBuilder();
  final offsets = <int>[];
  void put(String s) => out.add(latin1.encode(s));
  void obj(int n, String body) {
    offsets.add(out.length);
    put('$n 0 obj\n$body\nendobj\n');
  }

  put('%PDF-1.4\n');
  obj(1, '<< /Type /Catalog /Pages 2 0 R >>');
  obj(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  obj(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>');
  offsets.add(out.length);
  put('4 0 obj\n<< /Type /XObject /Subtype /Image /Width $w /Height $h /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${data.length} >>\nstream\n');
  out.add(data);
  put('\nendstream\nendobj\n');
  const content = 'q 595 0 0 842 0 0 cm /Im0 Do Q';
  obj(5, '<< /Length ${content.length} >>\nstream\n$content\nendstream');
  final xref = out.length;
  put('xref\n0 6\n0000000000 65535 f \n');
  for (final o in offsets) {
    put('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  put('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.toBytes();
}
