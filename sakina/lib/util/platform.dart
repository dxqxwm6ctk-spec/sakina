import 'package:flutter/foundation.dart';

/// Windows, macOS or Linux: no home-screen widgets, compass, background audio
/// service or push, and a window instead of a phone screen.
bool get isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);
