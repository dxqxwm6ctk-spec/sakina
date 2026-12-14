import 'prayer_month_screen.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:provider/provider.dart';

import '../services/notify.dart';
import 'adhan_sound_sheet.dart';
import '../services/prayer.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import '../util/arabic.dart';
import '../widgets/common.dart';
import '../l10n/tr.dart';
import '../util/platform.dart';

String compassName(double deg) {
  final n = [tr('شمال'), tr('شمال شرق'), tr('شرق'), tr('جنوب شرق'), tr('جنوب'), tr('جنوب غرب'), tr('غرب'), tr('شمال غرب')];
  return n[((deg % 360) / 45).round() % 8];
}

/// «أوقات الصلاة والقبلة» (screen 09).
class PrayerScreen extends StatelessWidget {
  const PrayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final prayer = context.watch<PrayerService>();
    final app = context.watch<AppState>();
    final now = DateTime.now();
    final slots = prayer.today;
    final next = prayer.next;
    final q = prayer.qibla;

    final rows = <Widget>[];
    for (final (i, s) in slots.indexed) {
      final isNext = s.key == next.key && s.time.day == next.time.day;
      final past = s.time.isBefore(now) && !isNext;
      final c = isNext ? t.onAccent : (past ? t.faint : t.ink);
      rows.add(Container(
        height: isNext ? 56 : 48,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: isNext ? t.accent : null,
          border: i < slots.length - 1 && !isNext ? Border(bottom: BorderSide(color: t.lineSoft)) : null,
        ),
        child: Row(children: [
          Text(s.name, style: sans(isNext ? 16 : 15, w: isNext ? FontWeight.w600 : FontWeight.w400, color: c)),
          const Spacer(),
          if (isNext) ...[
            Text(tr('بعد {0}', [arCountdown(s.time.difference(now))]), style: sans(12, color: t.dark ? t.accentSub : t.accentHi)),
            const SizedBox(width: 10),
          ],
          Text(arTime(s.time), style: sans(isNext ? 16 : 15, w: isNext ? FontWeight.w600 : FontWeight.w400, color: c)),
        ]),
      ));
    }

    return SkScaffold(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        const BackHeader(title: ''),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(prayer.cityLabel, style: amiri(30, color: t.ink, height: 1.3)),
              Text('${calcMethods[app.calcMethod]} · ${prayer.hasLocation ? tr('تحديد تلقائي') : tr('اضغط «تغيير» لتحديد موقعك')}', style: sans(12, color: t.muted)),
            ]),
          ),
          GestureDetector(
            onTap: () => showModalBottomSheet(context: context, backgroundColor: t.bg, isScrollControlled: true, builder: (_) => const PrayerSettingsSheet()),
            child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(tr('تغيير'), style: sans(13, color: t.accent))),
          ),
        ]),
        const SizedBox(height: 18),
        Center(child: QiblaCompass(qibla: q)),
        const SizedBox(height: 12),
        Text(tr('اتجاه القبلة {0}° · {1}', [ar(q.round()), compassName(q)]), textAlign: TextAlign.center, style: sans(13, color: t.muted)),
        const SizedBox(height: 18),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(20)),
          child: Column(children: rows),
        ),
        const SizedBox(height: 16),
        GroupCard(children: [
          RowTile(
            label: tr('جدول مواقيت الشهر'),
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrayerMonthScreen())),
          ),
          RowTile(
            label: tr('تنبيه الأذان'),
            trailing: SkSwitch(
              value: app.adhanAlerts,
              onChanged: (v) async {
                if (v) await Notify.requestPermission();
                app.setAdhanAlerts(v);
                await Notify.reschedule(app, prayer);
              },
            ),
          ),
          if (app.adhanAlerts) RowTile(label: tr('صوت الأذان'), value: adhanSoundLabel(app), chevron: true, onTap: () => showAdhanSoundSheet(context)),
        ]),
      ]),
    );
  }
}

class QiblaCompass extends StatelessWidget {
  const QiblaCompass({super.key, required this.qibla, this.size = 200});
  final double qibla, size;

  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    return StreamBuilder<CompassEvent>(
      stream: kIsWeb || isDesktop ? null : FlutterCompass.events,
      builder: (context, snap) {
        final heading = snap.data?.heading;
        final rot = -(heading ?? 0) * math.pi / 180;
        final aligned = heading != null && ((qibla - heading + 540) % 360 - 180).abs() < 4;
        return SizedBox(
          width: size,
          height: size,
          child: Transform.rotate(
            angle: rot,
            child: Stack(alignment: Alignment.center, children: [
              Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: aligned ? t.accent : t.border, width: aligned ? 2 : 1))),
              Positioned.fill(child: Padding(padding: const EdgeInsets.all(14), child: CustomPaint(painter: _DashedCircle(t.line)))),
              Positioned(top: 8, child: Transform.rotate(angle: -rot, child: Text(tr('ش'), style: sans(11, color: t.faint)))),
              Positioned(bottom: 8, child: Transform.rotate(angle: -rot, child: Text(tr('ج'), style: sans(11, color: t.faint)))),
              Transform.rotate(
                angle: qibla * math.pi / 180,
                child: SizedBox(
                  width: 3,
                  height: 150,
                  child: Column(children: [
                    Expanded(child: Container(decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(2)))),
                    const Expanded(child: SizedBox()),
                  ]),
                ),
              ),
              Container(width: 14, height: 14, decoration: BoxDecoration(color: t.gold, shape: BoxShape.circle)),
            ]),
          ),
        );
      },
    );
  }
}

class _DashedCircle extends CustomPainter {
  _DashedCircle(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke;
    const n = 60;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Offset.zero & s, i * 2 * math.pi / n, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle o) => o.c != c;
}

class PrayerSettingsSheet extends StatelessWidget {
  const PrayerSettingsSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.sk;
    final prayer = context.watch<PrayerService>();
    final app = context.watch<AppState>();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .8,
      builder: (context, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(22, 16, 22, 30), children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        Text(tr('الموقع'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          RowTile(
            label: tr('تحديد موقعي تلقائياً'),
            sub: prayer.error,
            trailing: prayer.locating
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: t.accent))
                : Icon(Icons.my_location_rounded, color: t.accent, size: 20),
            onTap: () async {
              await prayer.locate();
              await Notify.reschedule(app, prayer);
            },
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (name, la, lo) in presetCities)
            SkChip(name, selected: prayer.city == name, onTap: () {
              prayer.setManual(la, lo, name);
              Notify.reschedule(app, prayer);
            }),
        ]),
        const SizedBox(height: 20),
        Text(tr('طريقة الحساب'), style: sans(12, color: t.faint)),
        const SizedBox(height: 8),
        GroupCard(children: [
          for (final e in calcMethods.entries)
            RowTile(
              label: e.value,
              height: 46,
              trailing: app.calcMethod == e.key ? Icon(Icons.check_rounded, color: t.accent, size: 20) : null,
              onTap: () {
                app.setCalc(e.key, app.hanafiAsr);
                Notify.reschedule(app, prayer);
              },
            ),
        ]),
        const SizedBox(height: 12),
        GroupCard(children: [
          RowTile(label: tr('العصر على المذهب الحنفي'), trailing: SkSwitch(value: app.hanafiAsr, onChanged: (v) => app.setCalc(app.calcMethod, v))),
        ]),
      ]),
    );
  }
}
