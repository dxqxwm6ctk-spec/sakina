import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/screens/mushaf/mushaf_overlay.dart';

void main() {
  test('a slow drag moves page by page', () {
    expect(scrubAcceleration(0.05), 1);
    expect(scrubAcceleration(0.25), 1);
  });
  test('a quicker drag speeds up smoothly', () {
    final a = scrubAcceleration(0.5), b = scrubAcceleration(1), c = scrubAcceleration(1.5);
    expect(a, greaterThan(1));
    expect(b, greaterThan(a));
    expect(c, greaterThan(b));
    expect(b, closeTo(5.9, .3));
  });
  test('a swipe is capped', () {
    expect(scrubAcceleration(3), 12);
    expect(scrubAcceleration(10), 12);
  });
}
