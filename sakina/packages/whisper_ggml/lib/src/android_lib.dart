import 'dart:ffi';

import 'package:universal_io/io.dart';

/// Opens the fastest build of the native library this phone can run.
///
/// arm64 phones since about 2018 have dot-product and half-float
/// instructions, which quantized models run much faster on. A core without
/// them stops the app with SIGILL, so every core has to list them.
///
/// Always use this rather than opening a library by name: each build keeps its
/// own parked model.
DynamicLibrary openAndroidWhisper() {
  if (Abi.current() == Abi.androidArm64) {
    try {
      if (hasFastArm(File('/proc/cpuinfo').readAsStringSync())) {
        return DynamicLibrary.open('libwhisper_v82.so');
      }
    } on Object {
      // Unreadable, or not packaged: the baseline build runs everywhere.
    }
  }
  return DynamicLibrary.open('libwhisper.so');
}

/// Whether every core in [cpuinfo] has the instructions `libwhisper_v82.so`
/// was compiled for.
bool hasFastArm(String cpuinfo) {
  final cores = [
    for (final line in cpuinfo.split('\n'))
      if (line.startsWith('Features'))
        line.substring(line.indexOf(':') + 1).trim().split(RegExp(r'\s+')).toSet(),
  ];
  return cores.isNotEmpty &&
      cores.every((f) => f.containsAll(const ['asimddp', 'fphp', 'asimdhp']));
}
