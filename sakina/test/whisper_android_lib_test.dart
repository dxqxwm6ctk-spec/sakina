import 'package:flutter_test/flutter_test.dart';
import 'package:whisper_ggml/src/android_lib.dart';

String cpu(List<String> cores) => [
      for (final (i, f) in cores.indexed) 'processor\t: $i\nFeatures\t: $f\nCPU architecture: 8\n',
    ].join('\n');

void main() {
  const old = 'fp asimd evtstrm aes pmull sha1 sha2 crc32';
  const fast = '$old atomics fphp asimdhp cpuid asimdrdm lrcpc dcpop asimddp';

  test('the fast library needs every core to have its instructions', () {
    expect(hasFastArm(cpu([fast, fast])), isTrue);
    expect(hasFastArm(cpu([old, old])), isFalse);
    expect(hasFastArm(cpu([fast, old])), isFalse);
    expect(hasFastArm(cpu(['$old fphp asimdhp'])), isFalse);
    expect(hasFastArm(''), isFalse);
  });
}
