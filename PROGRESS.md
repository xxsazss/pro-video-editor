# PROGRESS.md

Last updated: 2026-12-25
Branch: `arch/memory-governor-project-core`
Base: `step-12-real-video-preview` (PR #1 open, unmerged)

## Measurement policy

No physical device is available. Every RAM / FPS / battery figure in this
project is **unmeasured** until it is captured on real hardware. Host tests
prove logic, not device performance.

## Verification log

Commands actually executed in the sandbox (Flutter 3.50.4 / Dart 3.14.4,
rustc 1.85.1, g++ 14.2.0, Python 3.13.18, pytest 9.0.3):

| Suite | Command | Result |
|---|---|---|
| Rust | `cargo test` | 75 passed (21 lib/FFI + 9 memory + 6 pool + 20 project + 7 stream + 12 timeline ops) |
| Rust streaming | `cargo test --test test_stream` | 10000-frame recycle, peak memory flat vs clip length, budget-denial and error release (see `src/stream.rs`) |
| C++ native FFI | `g++ ... native/test_native_ffi.cpp` + host CMake | all passed; `libpro_native.so` exports `pro_roto_refine`, `pro_roto_rim_glow`, `pro_outpaint_mirror` |
| Rust | `cargo build` | ok, produces `target/debug/libpro_video_core.so` |
| C++ roto | `g++ -std=c++17 -O2 native/roto_refine.cpp native/test_roto.cpp -o t && ./t` | 3/3 passed |
| C++ outpaint | `g++ -std=c++17 -O2 native/outpaint_fill.cpp native/test_outpaint.cpp -o t && ./t` | all passed |
| Python | `python3 -m pytest -q` | 13 passed |
| Flutter | `flutter test` | 11 passed (6 widget + 5 native-bridge FFI against the host-built `libpro_video_core.so`); with the library removed the 5 FFI tests fail by design (exit 1) instead of skipping |
| Android JVM unit tests | `./gradlew :app:testDebugUnitTest` (CI) | pending first CI run |
| APK | `flutter build apk --debug` + `unzip -l` verification (CI) | pending first CI run |
| Flutter | `flutter analyze --no-fatal-infos` | 0 errors (17 pre-existing deprecation infos, none in new code) |
| APK | `flutter build apk` | **not run** (no Android SDK in sandbox) |

## Requirements checklist

| # | Requirement | Status |
|---|---|---|
| R1 | Offline-first Android video editor | partial |
| R2 | Fast on low-RAM phones | partial (governor + budgets in Rust, device performance unmeasured) |
| R3 | Flutter is UI only; decode/render/AI in Rust/C++ over FFI, off the UI thread | partial (Rust/C++ core over Dart FFI + JNI; MediaCodec pipeline in Kotlin; Flutter preview still uses `video_player` until the platform-view wiring lands) |
| R4 | MediaCodec decode/encode, OpenGL ES effects, zero-copy surfaces | partial (`MediaCodecPreviewPlayer` decode-to-Surface and `MediaCodecFrameExporter` decode-to-encode-surface-to-muxer implemented in Kotlin, frame lifetimes charged to the Rust governor/pool via JNI; device runtime **unmeasured**, OpenGL ES effects still missing) |
| R5 | Fixed-size frame pools, never hold a whole clip in RAM | REAL core + Kotlin accounting (`src/stream.rs`, JNI leases, JVM fake-accountant tests in CI); device runtime pending CI/first device |
| R6 | Proxy editing (360p/480p preview, originals for export) | partial (quality enum + `proxy_path` field exist; no proxy generation yet) |
| R7 | Central memory governor (per-tier budgets, one model at a time, unload, memory pressure) | core REAL (`src/memory.rs` + FFI + Dart bridge, host/FFI tests pass) |
| R8 | 2 GB phone: app peak < 350 MB, AI job peak < 500 MB | budgets encoded as constants; device values **unmeasured** |
| R9 | Pro editing features 1-9 (see below) | mostly missing |
| R10 | On-device AI downloaded on demand, never bundled | missing |
| R11 | License register (LICENSES.md) | this milestone |
| R12 | APK with all native libraries built in CI | in progress (CI job builds Rust + C++ for arm64-v8a/armeabi-v7a, packages via jniLibs, verifies with `unzip -l`; awaiting first green run) |
| R13 | No secrets in files/logs | enforced |

## Feature audit

Legend: **REAL** = implemented and exercised by a host test or real plugin call.
**SIMULATED** = UI/logic exists but the real work is not performed.
**MISSING** = not present. "Untested on device" is called out wherever it applies.

### App shell and playback

| Feature | State | Evidence |
|---|---|---|
| App shell, dark theme, bottom tool row | REAL | `app/lib/main.dart` (`ProVideoEditorApp`, `EditorScreen`) |
| Real video preview playback | REAL (untested on device) | `app/lib/video_preview.dart` `VideoPlayerEngine.load/play/pause/seek`; widget test injects `_FakeEngine` |
| Gallery import | REAL (untested on device) | `app/lib/main.dart:141` `ImagePicker().pickVideo`; falls back to bundled asset |
| Bundled sample clip | REAL | `app/assets/sample_clip.mp4` (3.0 s, 640x360, H.264 Baseline + AAC, 340 KB) |
| Play / pause | REAL | `main.dart:120` `_togglePlay`; `video_preview.dart` controller |
| Timeline playhead | REAL | `main.dart:117` playhead follows decoder position |
| Tap / drag timeline seek | REAL | `app/lib/timeline_widget.dart` `onTapUp` / `onHorizontalDragUpdate` |
| Multi-track timeline (video / audio / fx) | SIMULATED | `timeline_widget.dart` paints three fixed labelled lanes; no track data model exists |
| Keyframe diamonds | SIMULATED | `main.dart:161` `_addKeyframe` writes a `List<double>`; no parameter tracks |
| Bezier curve editor | REAL UI, SIMULATED effect | `app/lib/curve_editor.dart`; drives the painted preview only, no real parameter animation |
| Aspect toggle 16:9 / 9:16 | REAL | `main.dart:292` |
| Device tier detection (low/high) | REAL | `app/lib/video_preview.dart` `detectDeviceTier` (cores + screen width) |
| Lite preview mode (drops blur overlays) | REAL | `roto_panel.dart` `lowEnd` branch |
| Graceful fallback when no plugin | REAL | `video_preview.dart` painted fallback; `_FailingEngine` test |
| Export | SIMULATED | `render_pipeline.dart` builds an ffmpeg argument list; `main.dart:210` "Start Render" only sets a status string, nothing is executed |
| Selection-based processing (0.5-5.0 s) | SIMULATED | `main.dart:173` clamps the whole clip to 5.0 s; no in/out selection UI |

### Pro AI tools (all five)

| Feature | State | Evidence |
|---|---|---|
| Puppeteer 2D mesh preview | SIMULATED | `app/lib/puppeteer_panel.dart` `CustomPainter`; `src/lib.rs` `PuppeteerRig::deform_frame` is real math but exports nothing |
| Smart rotoscoping | SIMULATED | `roto_panel.dart` painter; `native/roto_refine.cpp` real pixel code, not wired to the app |
| AI voice / dub | SIMULATED | `voice_panel.dart` painter; `src/audio_dsp.rs` real DSP, no FFI, unused |
| Outpainting / scene fill | SIMULATED | `outpaint_foley_panel.dart` painter; `native/outpaint_fill.cpp` real, unwired; the export filter is a separate simple FFmpeg chain |
| AI foley | SIMULATED | `outpaint_foley_panel.dart` painter; `src/foley_engine.rs` real detector, no FFI, unused |
| AI model registry | SIMULATED | `ai_models/registry.py` is static spec data; no weights, no downloader, no runtime |

### Pro editing features 1-9

| # | Feature | State | Evidence |
|---|---|---|---|
| 1 | Non-destructive project format, unlimited undo/redo, autosave, crash recovery | REAL core (M2) | `src/project.rs` (`ProjectOp` apply/invert, `ProjectHistory`, `ProjectStore` atomic save/autosave/recover), FFI in `src/ffi.rs`, Dart bridge in `app/lib/native_bridge.dart`; editor UI not yet wired to it (M3/M4) |
| 2 | Multi-track timeline (video/audio/text/stickers), ripple/roll/slip/slide/split/snap/markers | REAL core (M4) | `src/project.rs`: `RippleDeleteClip`, `RippleTrimClip`, `RollEdit`, `SlipClip`, `SlideClip`, `AddMarker`/`RemoveMarker`, `snap_time`; all invertible with undo/redo, 12 tests incl. FFI history; timeline widget not yet driven by this model (UI pending) |
| 3 | Keyframes for every parameter, speed ramping, reverse, freeze frame | MISSING | single easing preset, `List<double>` of times |
| 4 | Color: curves, wheels, HSL, LUT, scopes | MISSING | none |
| 5 | Transitions, blend modes, masks, chroma key, PiP | MISSING | none |
| 6 | Motion tracking, stabilization | MISSING | none |
| 7 | Audio mixer, EQ, compressor, ducking, waveform, beat detection | MISSING | none |
| 8 | Titles with Hindi/Urdu shaping and RTL | MISSING | none |
| 9 | Export presets to 4K, background export, resume | MISSING | command string only |

### Memory architecture

| Requirement | State | Evidence |
|---|---|---|
| Flutter UI only; decode/render/AI off the UI thread in Rust/C++ | PARTIAL | Dart preview still `video_player`; Rust core reachable from Dart FFI and from Kotlin MediaCodec via JNI (`src/jni.rs`, `NativeCore.kt`); MediaCodec decode loop runs on its own thread |
| MediaCodec decode/encode | PARTIAL (compile verification pending CI) | `MediaCodecPipeline.kt`: preview decode-to-Surface player and video export decode-to-encode-to-muxer, both charging every frame lifetime to the Rust governor/pool; export entry point via MethodChannel `pro_video_editor/media_codec`; device behaviour untested |
| OpenGL ES effects, zero-copy surfaces | MISSING | none |
| Fixed-size frame pools | REAL core | `src/pool.rs`; stale-handle rejection tested in Rust and through Dart FFI |
| Proxy editing | PARTIAL | `PreviewQuality` (Proxy360/Proxy480/Full) + clip `proxy_path`; no proxy encoder yet |
| Memory governor, one model at a time, unload, memory pressure | REAL core | `src/memory.rs`: budgets, single-resident-model rule, critical-pressure unload, quality degradation; tested in Rust and through Dart FFI |
| 350 MB / 500 MB budgets | unmeasured | encoded in `MemoryBudget::LOW_2GB`; no device measurement exists |

### AI pipeline

| Requirement | State |
|---|---|
| On-demand download, never bundled | MISSING (no models at all) |
| Progress, resume, SHA-256, delete, free-space check, non-AI fallback | MISSING |
| whisper.cpp tiny captions | MISSING |
| Silence / filler removal, scene detection, beat-sync | MISSING |
| Roto: MediaPipe / MODNet INT8 | MISSING |
| Auto reframe | MISSING |
| Voice cleanup: RNNoise / DeepFilterNet | MISSING |
| Puppeteer: MediaPipe landmarks + GPU warp | MISSING |
| Auto foley + licensed sound bank | MISSING |
| TTS incl. Hindi | MISSING |
| Lip sync | MISSING (must be commercially licensed or omitted) |
| Scene fill labelled non-generative | MISSING (current outpaint is edge fill only) |

### Build, native libraries and licensing

| Item | State | Evidence |
|---|---|---|
| Rust core compiled for host | REAL | `cargo test` |
| C++ native compiled for host | REAL | CI `g++` steps |
| Rust `.so` packaged into the APK | MISSING | CI APK step never builds it |
| Android platform dir committed | MISSING | `app/android` absent; CI generates it |
| APK built in CI | PARTIAL | `.github/workflows/ci.yml` builds debug APK only on `workflow_dispatch`, without native libs |
| `LICENSES.md` | MISSING | this milestone adds it |
| Secrets in files/logs | none | token used only inline, removed from git config |

## Milestones

| Milestone | Scope | Status |
|---|---|---|
| M1 | Audit, PROGRESS.md, LICENSES.md | done |
| M2 | Memory governor, frame pool, project format, undo/redo, autosave + crash recovery (feature 1) | done (Rust core + FFI + Dart bridge + tests; see verification log) |
| M3 | FFI surface + Dart bridge for M2; Android native libs in CI; MediaCodec routing through pool/governor | in progress (FFI + Dart bridge done and fail-if-missing in CI; Android native CI job written, awaiting green run; MediaCodec native code written, device runtime pending) |
| M4 | Multi-track timeline model + edit ops (feature 2) | core done (Rust ops + snap + markers + tests); timeline UI wiring pending |
| M5 | Keyframes/bezier/speed ramp/reverse/freeze (feature 3) | pending |
| M6 | Color (feature 4) | pending |
| M7 | Transitions/blend/masks/chroma key/PiP (feature 5) | pending |
| M8 | Motion tracking + stabilization (feature 6) | pending |
| M9 | Audio (feature 7) | pending |
| M10 | Titles, Hindi/Urdu shaping, RTL (feature 8) | pending |
| M11 | Export presets/background/resume (feature 9) | pending |
| M12 | On-device AI pipeline + model manager | pending |

## Blockers

- No Android SDK/NDK in the sandbox, so `flutter build apk` and device behaviour
  cannot be executed here. CI is the only place the APK can be produced.
- No device, so RAM/FPS targets stay unmeasured.
- Lip sync is blocked on finding a commercially licensed model; it will be
  reported as omitted if none is found.

## Next step

M3 verification: first green CI run of `build-android-apk` (Rust + C++ for
arm64-v8a/armeabi-v7a via cargo-ndk + CMake, `unzip -l` APK verification,
Android JVM unit tests) plus the `testDebugUnitTest` result for the Kotlin
frame-accounting tests. MediaCodec preview/export device behaviour stays
**pending** until run on hardware; Flutter preview still uses `video_player`
until a platform-view Surface is wired. Then M4 UI: drive the timeline widget
from the Rust project model through the Dart bridge.

M2 defects found by its own new tests and fixed in the same milestone:
`FramePool::clear` did not invalidate outstanding handles (stale handle could
alias a new frame); `ProjectHistory::undo/redo` dropped the op when inversion
failed (now transactional: history is unchanged on failure).

Known pre-existing defects still open (not M2/M3 regressions): Dart `EasingPreset`
duplicates Rust `cubic_bezier_ease` instead of calling the bridge; C++
`extract_rim_glow` treats out-of-range neighbours as edge.
