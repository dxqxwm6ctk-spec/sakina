import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/services/dhikr_count.dart';
import 'package:sakina/services/dhikr_listen.dart';

const ibrahimiyya = 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ إِنَّكَ حَمِيدٌ مَجِيدٌ';

int _count(String dhikr, List<String> pieces) {
  final c = DhikrCounter(dhikr);
  return pieces.fold(0, (n, p) => n + c.add(p));
}

/// [secs] of a 220 Hz tone (speech) or silence, as PCM16 bytes.
Uint8List _pcm(double secs, {bool voice = true}) {
  final n = (secs * 16000).round();
  final s = Int16List(n);
  for (var i = 0; i < n; i++) {
    s[i] = voice ? (6000 * math.sin(2 * math.pi * 220 * i / 16000)).round() : ((i * 7919) % 61 - 30);
  }
  return s.buffer.asUint8List();
}

void main() {
  group('counter', () {
    test('one pass per piece', () {
      expect(_count('سُبْحانَ اللهِ وَبِحَمْدِهِ', List.filled(6, 'سبحان الله وبحمده')), 6);
    });
    test('misheard words still count', () {
      expect(_count('سُبْحانَ اللهِ وَبِحَمْدِهِ', ['سبحان الله وبحمدة', 'سبحان الله بحمده', 'سبحان اللهِ وبحند']), 3);
    });
    test('two passes heard in one piece count twice', () {
      expect(_count('أسْتَغْفِرُ اللهَ وَأتُوبُ إلَيْهِ', ['استغفر الله واتوب اليه استغفر الله واتوب اليه']), 2);
    });
    test('a pass cut in two at a pause counts once', () {
      expect(_count(ibrahimiyya, ['اللهم صل على محمد وعلى ال محمد', 'كما صليت على ابراهيم وعلى ال ابراهيم انك حميد مجيد']), 1);
    });
    test('a pass missing a few words still counts', () {
      expect(_count(ibrahimiyya, ['اللهم صلي على محمد وعلى آل محمد كما صليت على إبراهيم انك حميد مجيد']), 1);
    });
    test('short dhikr', () {
      expect(_count('سُبْحانَ اللهِ', List.filled(8, 'سبحان الله')), 8);
      expect(_count('اللهُ أَكْبَرُ', ['الله اكبر', 'الله اكبر']), 2);
    });
    test('other speech and Quran count nothing', () {
      expect(_count('سُبْحانَ اللهِ وَبِحَمْدِهِ', ['قل هو الله احد الله الصمد لم يلد ولم يولد']), 0);
      expect(_count(ibrahimiyya, ['الحمد لله رب العالمين الرحمن الرحيم']), 0);
      expect(_count('أسْتَغْفِرُ اللهَ وَأتُوبُ إلَيْهِ', ['ذهبت اليوم الى السوق واشتريت بعض الخضار']), 0);
    });
    test('half a pass waits, and is dropped if never finished', () {
      final c = DhikrCounter(ibrahimiyya);
      expect(c.add('اللهم صل على محمد وعلى ال محمد'), 0);
      expect(c.add('ذهبت اليوم الى السوق'), 0);
      expect(c.add('اللهم صل على محمد وعلى ال محمد كما صليت على ابراهيم وعلى ال ابراهيم انك حميد مجيد'), 1);
    });
  });

  group('pause splitter', () {
    test('cuts at pauses, ignores clicks', () {
      final v = PauseSplitter();
      var pieces = 0;
      void feed(Uint8List b) {
        // Fed in uneven chunks, as the microphone delivers them.
        for (var o = 0; o < b.length; o += 1234) {
          if (v.feed(Uint8List.sublistView(b, o, math.min(b.length, o + 1234))) != null) pieces++;
        }
      }

      feed(_pcm(2, voice: false)); // room tone first, for the noise floor
      for (var i = 0; i < 5; i++) {
        feed(_pcm(1.2));
        feed(_pcm(.5, voice: false));
      }
      feed(_pcm(.1)); // a click
      feed(_pcm(.6, voice: false));
      expect(pieces, 5);
    });
    test('a short breath inside a pass does not cut it', () {
      final v = PauseSplitter();
      var pieces = 0;
      for (final b in [_pcm(2, voice: false), _pcm(1), _pcm(.12, voice: false), _pcm(1), _pcm(.6, voice: false)]) {
        if (v.feed(b) != null) pieces++;
      }
      expect(pieces, 1);
    });
  });

  test('wav header', () {
    final w = wavBytes(Int16List.fromList([1, -1, 2]), 16000);
    expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(w.sublist(8, 12)), 'WAVE');
    expect(w.length, 44 + 6);
    expect(ByteData.sublistView(w).getUint32(24, Endian.little), 16000);
  });
}
