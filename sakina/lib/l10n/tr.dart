import 'package:flutter/widgets.dart';

import 'en.dart';

/// App language. Arabic strings are the keys; English comes from [enStrings].
class L10n {
  static String code = 'ar';
  static bool get en => code == 'en';
  static TextDirection get dir => en ? TextDirection.ltr : TextDirection.rtl;
}

/// Translates an Arabic UI string; `{0}`, `{1}`… are filled from [args].
String tr(String key, [List<Object?> args = const []]) {
  var s = L10n.en ? (enStrings[key] ?? key) : key;
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}
