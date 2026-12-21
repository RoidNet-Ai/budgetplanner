# QA frame harness

The three QA frame tests generate screenshots with fixed fonts. They do not use a host font fallback.

`test/support/qa_fonts.dart` loads Material Icons from the Flutter SDK and asks `tool/merge_qa_fonts.py` to build regular and bold Roboto faces from the Flutter SDK's Roboto plus Noto Naskh Arabic and Noto Sans Devanagari. The generated faces live under `build/qa_fonts/` and are not committed. The helper fails loudly if the merge cannot run or if an input does not match the pinned SHA-256; it never substitutes an available system face.

Requirements:

- Flutter SDK tag `3.50.3`, with `FLUTTER_ROOT` set to the SDK root.
- Noto core font package at `/usr/share/fonts/truetype/noto`; the exact Arabic and Devanagari source files are SHA-256 checked by the merge script.
- `python3 -m pip install -r tool/qa_fonts_requirements.txt` (`fontTools==4.65.0`).

Run all three frame files in one pass from the repo root:

```sh
QA_SHOTS=1 FLUTTER_ROOT=/path/to/flutter flutter test --update-goldens \
  test/qa_learn_frame_test.dart \
  test/qa_period_frame_test.dart \
  test/qa_rtl_frames_test.dart
```

The suite writes 15 goldens: 4 course frames, 6 period/calculator/payday frames, and 5 RTL frames. Open every generated PNG and inspect it before accepting the images. This local command does not dispatch GitHub Actions. Store-art capture in `test/qa_store_shots_test.dart` is a separate harness.

The Python merge is safe to reuse through its lock and input manifest, but the Dart font load must run inside every `testWidgets` body. Caching its `Future` across tests made the first widget test pass and the next test stall in the full file; the eventual report was only the generic "The exception was caught asynchronously", which did not identify the binding-lifetime issue. Keep the font registration per test and the generated font files cached on disk.
