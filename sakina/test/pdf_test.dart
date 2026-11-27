import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/screens/prayer_month_screen.dart';

void main() {
  test('one-page PDF from an image', () async {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(const ui.Rect.fromLTWH(0, 0, 200, 280), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    c.drawRect(const ui.Rect.fromLTWH(20, 20, 160, 30), ui.Paint()..color = const ui.Color(0xFFD9A62E));
    final img = await rec.endRecording().toImage(200, 280);
    final pdf = await pdfFromImage(img);
    expect(String.fromCharCodes(pdf.take(8)), startsWith('%PDF-1.4'));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });
}
