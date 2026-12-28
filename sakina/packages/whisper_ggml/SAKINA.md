# whisper_ggml 2.14.1, changed for Sakina

Upstream: https://github.com/sk3llo/whisper_ggml (MIT). macOS, Linux, the
example and the tests are left out. Our native changes are marked `sakina:` and
are the same in `android/src/whisper/main.cpp` (also used by Windows) and
`ios/.../whisper_flutter_plus.cpp`; keep the two in step.

* Encodes only the audio heard (`audio_ctx`), not a full 30 s every time.
* One greedy pass, no retries, no timestamps, and a cap on tokens.
* The step between passes follows how long the last pass took (0.6 to 2 s).
* A window past 6 s ends at a breath (0.35 s) instead of growing to 25 s, and
  keeps only silence for the next one. The hint goes to the first window only.
* `WhisperLiveSession.hardCuts` counts windows cut mid-speech.
* Android arm64 also builds `libwhisper_v82.so` (dot-product and half-float),
  opened only when every core supports it.

Do not lower `STREAM_CTX_MIN` or `STREAM_CTX_MARGIN` without measuring: smaller
values made the Quran model repeat phrases on half-heard words.
* FFmpeg is not bundled (it was ~7 MB of the download): `transcribe` takes only a
  16 kHz 16-bit PCM WAV, and other files are refused instead of converted.
