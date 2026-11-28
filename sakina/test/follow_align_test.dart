import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/services/recitation_follow.dart';

List<FollowWord> _ws(String s) {
  final a = Ayah(1, 2, 148, 22, 0, 0, 2, s, s);
  return [for (final w in s.split(' ')) FollowWord(a, w)];
}

const ayah = 'ولكل وجهة هو موليها فاستبقوا الخيرات أين ما تكونوا يأت بكم الله جميعا إن الله على كل شيء قدير';

Map<WordState, int> _run(String heard, {List<int> commits = const []}) {
  final f = RecitationFollow.I;
  f.debugAlign(_ws(ayah), heard, commits: commits);
  final m = {for (final s in WordState.values) s: 0};
  for (final w in f.words) {
    m[w.state] = m[w.state]! + 1;
  }
  return m;
}

void main() {
  test('noisy but correct recitation has no misses', () {
    final r = _run('ولكل وجهه هو موليها فاستبقو الخيرات اينما تكونوا يات بكم الله جميعا ان الله علي كل شي قدير');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 19);
  });
  test('garbled words in between do not cause misses', () {
    final r = _run('ولكل وجه هوا مولي ها فستبقوا الخير ات اين ما تكون يأتي بكم الله جميع ان الله على كل شيء قدير');
    expect(r[WordState.missed], 0);
  });
  test('short common words do not jump ahead', () {
    final r = _run('ولكل وجهة هو موليها فاستبقوا الخيرات أين ما تكونوا يأت بكم الله');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 12);
  });
  test('a really skipped phrase is flagged', () {
    final r = _run('ولكل وجهة هو موليها تكونوا يأت بكم الله');
    expect(r[WordState.missed], 4);
  });
  test('a single forgotten word is flagged', () {
    final r = _run('ولكل وجهة هو موليها الخيرات أين ما تكونوا يأت بكم');
    expect(r[WordState.missed], 1);
    expect(RecitationFollow.I.words[4].state, WordState.missed);
  });
  test('a word or two lost at the model\'s window cut are not mistakes', () {
    // The model committed its window after «موليها» (4 heard words).
    final r = _run('ولكل وجهة هو موليها أين ما تكونوا يأت بكم', commits: [4]);
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 11);
  });
  test('a longer gap at a window cut is still flagged', () {
    final r = _run('ولكل وجهة هو موليها تكونوا يأت بكم الله', commits: [4]);
    expect(r[WordState.missed], 4);
  });
  test('a lone stray match ahead does not jump', () {
    // «الله» heard by mistake, then the reader carries on from where they were.
    final r = _run('ولكل وجهة الله هو موليها فاستبقوا');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 5);
  });
  test('a long session aligns incrementally with the same result', () {
    final f = RecitationFollow.I;
    final ws = _ws(ayah);
    f.debugAlign(ws, '');
    final full = 'ولكل وجهة هو موليها فاستبقوا الخيرات أين ما تكونوا يأت بكم الله جميعا إن الله على كل شيء قدير'.split(' ');
    // Grow the transcript one word at a time, as the model's partials do.
    for (var n = 1; n <= full.length; n++) {
      f.debugPartial(full.take(n).join(' '));
    }
    expect(f.pos, 19);
    expect(f.words.where((w) => w.state == WordState.missed), isEmpty);
  });
  test('unstable last word never jumps', () {
    final r = _run('ولكل وجهة هو قدير');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 3);
  });
  test('words the model joins or splits still count as read', () {
    final r = _run('ولكل وجهة هو مولي ها فاستبقوا الخيرات اينما تكونوا يأت بكم الله جميعا');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 13);
  });

  test('going back to fix a forgotten word clears the mistake', () {
    final r = _run('ولكل وجهة هو موليها الخيرات أين فاستبقوا الخيرات أين ما تكونوا');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 9);
  });
  test('re-reading the ayah from its start is followed', () {
    final r = _run('ولكل وجهة هو موليها ولكل وجهة هو موليها فاستبقوا');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 5);
  });
  test('words already read stay shown while re-reading', () {
    _run('ولكل وجهة هو موليها فاستبقوا الخيرات ولكل وجهة');
    final f = RecitationFollow.I;
    expect(f.pos, 2);
    for (var k = 0; k < 6; k++) {
      expect(f.words[k].state, WordState.read);
    }
  });
  test('a repeated common word alone does not pull back', () {
    final r = _run('ولكل وجهة هو موليها فاستبقوا الخيرات أين ما تكونوا يأت بكم الله جميعا إن الله على');
    expect(r[WordState.missed], 0);
    expect(RecitationFollow.I.pos, 16);
  });
  test('a lone short word the model drops is not a mistake', () {
    final f = RecitationFollow.I;
    final a = Ayah(1, 41, 48, 482, 0, 0, 25, 'وضل عنهم ما كانوا يدعون من قبل وظنوا ما لهم من محيص', 'وضل عنهم ما كانوا يدعون من قبل وظنوا ما لهم من محيص');
    f.debugAlign([for (final w in a.plain.split(' ')) FollowWord(a, w)], 'وضل عنهم ما كانوا يدعون من قبل وظنوا لهم من محيص');
    expect(f.words.where((w) => w.state == WordState.missed), isEmpty);
    expect(f.pos, 12);
  });
  test('a lone long word skipped is still a mistake', () {
    final f = RecitationFollow.I;
    final a = Ayah(1, 41, 48, 482, 0, 0, 25, 'وضل عنهم ما كانوا يدعون من قبل وظنوا ما لهم من محيص', 'وضل عنهم ما كانوا يدعون من قبل وظنوا ما لهم من محيص');
    f.debugAlign([for (final w in a.plain.split(' ')) FollowWord(a, w)], 'وضل عنهم ما يدعون من قبل وظنوا ما لهم من محيص');
    expect(f.words.where((w) => w.state == WordState.missed).map((w) => w.text), ['كانوا']);
  });
  test('the first time, the place jumps to the ayah the reader starts from', () {
    final f = RecitationFollow.I;
    f.debugAlign(_multi(_page), 'أولئك على هدى من ربهم وأولئك', seek: true);
    expect(f.words.where((w) => w.state == WordState.missed), isEmpty);
    expect(f.current!.ayah.number, 3);
    expect(f.pos, 20 + 6);
  });
  test('أعوذ بالله and the basmala before it are skipped', () {
    final f = RecitationFollow.I;
    f.debugAlign(_multi(_page), 'اعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم إن الذين كفروا سواء عليهم', seek: true);
    expect(f.words.where((w) => w.state == WordState.missed), isEmpty);
    expect(f.current!.ayah.number, 4);
  });
  test('two heard words are not enough to decide', () {
    final f = RecitationFollow.I;
    f.debugAlign(_multi(_page), 'والذين يؤمنون', seek: true);
    expect(f.pos, 0);
    expect(f.words.every((w) => w.state == WordState.pending), isTrue);
  });
  test('starting from the top still works', () {
    final f = RecitationFollow.I;
    f.debugAlign(_multi(_page), 'الذين يؤمنون بالغيب ويقيمون الصلاة', seek: true);
    expect(f.pos, 5);
    expect(f.words.where((w) => w.state == WordState.missed), isEmpty);
  });
}

// ---------------------------------------------------------------- start anywhere

List<FollowWord> _multi(List<String> ayat) {
  final out = <FollowWord>[];
  for (final (i, t) in ayat.indexed) {
    final a = Ayah(100 + i, 2, 1 + i, 3, 0, 0, 1, t, t);
    for (final w in t.split(' ')) {
      out.add(FollowWord(a, w));
    }
  }
  return out;
}

const _page = [
  'الذين يؤمنون بالغيب ويقيمون الصلاة ومما رزقناهم ينفقون',
  'والذين يؤمنون بما أنزل إليك وما أنزل من قبلك وبالآخرة هم يوقنون',
  'أولئك على هدى من ربهم وأولئك هم المفلحون',
  'إن الذين كفروا سواء عليهم أأنذرتهم أم لم تنذرهم لا يؤمنون',
];

