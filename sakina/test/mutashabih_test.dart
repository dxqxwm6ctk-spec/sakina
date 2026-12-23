import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/services/mutashabih.dart';
import 'package:sakina/services/recitation_follow.dart';

Ayah _a(int id, int surah, int n, String s) => Ayah(id, surah, n, 1, 0, 0, 1, s, s);

final baqara173 = _a(180, 2, 173, 'إنما حرم عليكم الميتة والدم ولحم الخنزير وما أهل به لغير الله فمن اضطر غير باغ ولا عاد فلا إثم عليه إن الله غفور رحيم');
final nahl115 = _a(2016, 16, 115, 'إنما حرم عليكم الميتة والدم ولحم الخنزير وما أهل لغير الله به فمن اضطر غير باغ ولا عاد فإن الله غفور رحيم');
final baqara58 = _a(65, 2, 58, 'وإذ قلنا ادخلوا هذه القرية فكلوا منها حيث شئتم رغدا وادخلوا الباب سجدا وقولوا حطة نغفر لكم خطاياكم وسنزيد المحسنين');
final araf161 = _a(1115, 7, 161, 'وإذ قيل لهم اسكنوا هذه القرية وكلوا منها حيث شئتم وقولوا حطة وادخلوا الباب سجدا نغفر لكم خطيئاتكم سنزيد المحسنين');
final filler = _a(3000, 30, 1, 'الم غلبت الروم في أدنى الأرض وهم من بعد غلبهم سيغلبون');

List<FollowWord> _ws(Ayah a) => [for (final w in a.plain.split(' ')) FollowWord(a, w)];

void main() {
  final f = RecitationFollow.I;
  setUp(() => f.debugIndex = QuranIndex([baqara58, baqara173, nahl115, araf161, filler]));
  tearDown(() => f.debugIndex = null);

  test('a similar ayah\'s ending is caught (البقرة ١٧٣ ← النحل ١١٥)', () {
    f.debugAlign(_ws(baqara173), 'انما حرم عليكم الميته والدم ولحم الخنزير وما اهل به لغير الله فمن اضطر غير باغ ولا عاد فان الله غفور رحيم');
    expect(f.drift?.expected.id, baqara173.id);
    expect(f.drift?.said.id, nahl115.id);
  });

  test('going on with a similar ayah\'s words is caught (البقرة ٥٨ ← الأعراف ١٦١)', () {
    f.debugAlign(_ws(baqara58), 'واذ قيل لهم اسكنوا هذه القريه');
    expect(f.drift?.said.id, araf161.id);
  });

  group('the notice goes by itself', () {
    const slip = 'انما حرم عليكم الميته والدم ولحم الخنزير وما اهل به لغير الله فمن اضطر غير باغ ولا عاد فان الله غفور رحيم';
    const next = ['قل هو نبأ عظيم أنتم عنه معرضون', 'والسماء ذات البروج واليوم الموعود', 'والتين والزيتون وطور سينين', 'لإيلاف قريش إيلافهم رحلة الشتاء'];
    List<FollowWord> session({int pageOfNext = 1}) => [
          ..._ws(baqara173),
          for (final (i, s) in next.indexed) ..._ws(Ayah(181 + i, 2, 174 + i, pageOfNext, 0, 0, 1, s, s)),
        ];

    test('after the two ayat that follow, not before', () {
      f.debugAlign(session(), slip);
      expect(f.drift, isNotNull);
      f.debugPartial('$slip ${next[0]} ${next[1].split(' ').take(4).join(' ')}');
      expect(f.current?.ayah.id, 182);
      expect(f.drift, isNotNull);
      f.debugPartial('$slip ${next[0]} ${next[1]}');
      expect(f.drift, isNull);
      expect(f.drifts, hasLength(1)); // still counted for the session
    });

    test('on the next page', () {
      f.debugAlign(session(pageOfNext: 2), slip);
      expect(f.drift, isNull);
    });
  });

  test('a correct recitation reports no similar ayah', () {
    f.debugAlign(_ws(baqara173), 'انما حرم عليكم الميته والدم ولحم الخنزير وما اهل به لغير الله فمن اضطر غير باغ ولا عاد فلا اثم عليه ان الله غفور رحيم');
    expect(f.drift, isNull);
    expect(f.drifts, isEmpty);
  });

  test('a plain slip with no similar ayah reports none', () {
    f.debugAlign(_ws(baqara58), 'واذ قلنا ادخلوا هذه القريه فكلوا منها كيف شاءوا رغدا وادخلوا الباب سجدا');
    expect(f.drift, isNull);
  });

  test('word diff marks the differing words', () {
    final (a, b) = wordDiff('فلا إثم عليه إن الله غفور رحيم'.split(' '), 'فإن الله غفور رحيم'.split(' '));
    expect(a, [false, false, false, false, true, true, true]);
    expect(b, [false, true, true, true]);
  });

  test('group diff marks what differs inside the shared stretch only', () {
    final m = groupDiff([
      'يبتغون فضلا من ربهم ورضوانا'.split(' '),
      'محمد رسول الله يبتغون فضلا من الله ورضوانا'.split(' '),
    ]);
    expect(m[0], [WordMark.shared, WordMark.shared, WordMark.shared, WordMark.differs, WordMark.shared]);
    expect(m[1].take(3), everyElement(WordMark.outside));
    expect(m[1][6], WordMark.differs);
  });

  test('the bundled mutashabihat are well formed', () {
    final doc = jsonDecode(File('assets/data/mutashabihat.json').readAsStringSync()) as Map<String, dynamic>;
    final groups = doc['groups'] as List;
    expect(groups.length, greaterThan(1000));
    for (final g in groups) {
      expect((g['n'] as String).trim(), isNotEmpty);
      for (final r in g['a'] as List) {
        expect(r[0], inInclusiveRange(1, 114));
        expect(r[1], greaterThanOrEqualTo(1));
      }
    }
  });
}
