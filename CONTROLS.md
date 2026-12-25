# Controls inventory

Status key: WORKS (verified) / BROKEN (verified not working) / SUSPECT (code audit shows a failure path; pending emulator reproduction) / NOT BUILT (no implementation).

Initial statuses are from the 2026-12-25 phone report plus code audit. The "Release emulator" column is filled in by the connectedReleaseAndroidTest run before any fix is claimed.

| # | Control | Location | Expected behavior | Status | Evidence |
|---|---|---|---|---|---|
| 1 | Tier toggle (Lite/Pro icon) | AppBar | Toggles preview tier, icon + tooltip flip | SUSPECT | Pure Dart setState; same rebuild path as playback. Phone group report: "many controls do nothing" |
| 2 | AI button | AppBar | Opens AI models sheet | WORKS (sheet) / NOT BUILT (download) | Sheet opens with Coming soon disclaimer; there is no Download button at all (`ai_models.dart`) |
| 3 | Import | AppBar | System picker; appends clip to project; failure shows error | BROKEN (silent failure mode) | Picker + preview work on phone. On append failure the status shows the same "Loaded:" text as success (`main.dart _importVideo`); if the op throws, nothing further happens |
| 4 | Export | AppBar | Opens export flow; Phase 2 adds options | BROKEN (no options) | Dialog/progress/cancel exist; no format/resolution/quality/name choices. Sample-asset projects end in a native error dialog |
| 5 | Video preview surface | Canvas | Plays current clip at playhead, sequenced across clips | WORKS | Phone-confirmed playback |
| 6 | "AI FX: Coming soon" chip | Preview overlay | Static label | NOT BUILT (labelled) | Static chip; no function |
| 7 | Clip tap | Timeline | Select clip + seek playhead | SUSPECT | Code calls onSelectClip + onSeek (`timeline_widget.dart`); pending emulator reproduction |
| 8 | Timeline tap/drag | Timeline | Seek/scrub playhead | WORKS | Phone playback interaction works; code path is Dart-only seek |
| 9 | Head trim drag | Timeline left handle | Trims clip head on release, undoable | BROKEN (reported group) | Goes through trimClip op; same silent-failure paths as Delete |
| 10 | Tail trim drag | Timeline right handle | Trims clip tail on release, undoable | BROKEN (reported group) | Same op path as #9 |
| 11 | Keyframe diamonds / markers | Timeline | Display only | WORKS (display) | Painted from project; no interaction claimed |
| 12 | Undo | Toolbar | Enabled after an edit; restores previous project; disabled state says why | BROKEN | Phone: does nothing. Code defects: `canUndo` native branch can throw during build; native-branch exceptions escape `applyOp` uncaught; `_runOp` has no try/catch so an escaping exception dies silently in an unawaited future |
| 13 | Redo | Toolbar | Enabled after undo; reapplies edit | BROKEN | Same defects as #12 |
| 14 | Split | Toolbar | Splits selected/current clip at playhead; visible error if playhead outside clip | BROKEN | Error dialog exists for the guard case, but op application has the same exception-escape silence as #12. Phone: does nothing |
| 15 | Move left | Toolbar | Moves clip one position left (re-pack) | BROKEN + silent | If no clip is resolved it returns silently (`main.dart`): no error, no feedback. Op path defects as #12 |
| 16 | Move right | Toolbar | Moves clip one position right (re-pack) | BROKEN + silent | Same as #15 |
| 17 | Delete (ripple) | Toolbar | Deletes selected/current clip, ripples later clips left | BROKEN | Phone: does nothing. Guard error exists only when no clip resolves; op path defects as #12 |
| 18 | Save | Toolbar | Writes project file; visible success or error | SUSPECT | `_writeProject` catches internally and the handler shows a dialog on false, but a throwing native save escapes `save()` callers elsewhere (export path) |
| 19 | Play / Pause | Toolbar | Toggles playback; label flips | WORKS | Phone-confirmed playback |
| 20 | Playhead time + KF counter | Toolbar | Displays current time and keyframe count | WORKS (display) | Painted from state |
| 21 | Curve button | Toolbar | Opens curve editor sheet | SUSPECT | Sheet + Done button in code; pending emulator reproduction |
| 22 | + KF | Toolbar | Adds keyframe at playhead on current clip | BROKEN (reported group) | Op path defects as #12; no-clip guard error exists |
| 23 | Playhead slider | Below toolbar | Scrub playhead; preview follows on release | WORKS | Dart-only seek path, same as #8 |
| 24 | Curve sheet preset chips | Curve sheet | Select easing preset for preview | SUSPECT | Changes preview paint phase only; pending reproduction |
| 25 | Curve sheet bezier canvas | Curve sheet | Drag control points | SUSPECT | Host widget test passes; release/emulator pending |
| 26 | Curve sheet Done | Curve sheet | Closes sheet | SUSPECT | Trivial pop; pending reproduction |
| 27 | AI models sheet Close | AI sheet | Closes sheet | SUSPECT | Trivial pop; pending reproduction |
| 28 | AI model rows | AI sheet | Display only (roadmap list) | NOT BUILT (labelled) | No download/install exists; Phase 3 builds the manager |
| 29 | AI tools section label | Bottom panel | "AI tools — Coming soon (preview only)" | WORKS (label) | Static text |
| 30 | Tool chips (Image-to-Motion, AI Voice & Dub, Outpaint, AI Foley, Smart Roto) | Bottom panel | Switch painted preview; status says Coming soon | NOT BUILT (labelled) | Paint-only previews (`puppeteer_panel.dart` etc. have no controls); no real processing |
| 31 | Motion preset chips | Bottom panel | Change preview paint | NOT BUILT (preview only) | setState paint parameter only |
| 32 | Roto effect chips | Bottom panel | Change preview paint | NOT BUILT (preview only) | setState paint parameter only |
| 33 | Voice tone chips + Lip-Sync chip | Bottom panel | Change preview paint | NOT BUILT (preview only) | setState paint parameter only |
| 34 | Outpaint mode chips | Bottom panel | Change preview paint | NOT BUILT (preview only) | setState paint parameter only |
| 35 | Foley type chips | Bottom panel | Change preview paint | NOT BUILT (preview only) | setState paint parameter only |
| 36 | Export dialog progress + Cancel export | Export dialog | Shows stage/%; Cancel stops export with visible cancelled state | SUSPECT | Code paths exist; never exercised on a device (emulator export tests call the exporter directly, bypassing UI) |
| 37 | Copy debug log | (new, Phase 1) | Copies device/ABI/native-status/error report to clipboard | NOT BUILT | To be added in Phase 1 fixes |
| 38 | Volume / mute | — | Phase 4 | NOT BUILT | No UI exists |
| 39 | Speed control | — | Phase 4 | NOT BUILT | Clips carry a speed field; no UI to change it |
| 40 | Crop | — | Phase 4 | NOT BUILT | No UI exists |
| 41 | Rotate | — | Phase 4 | NOT BUILT | No UI exists |
| 42 | Text overlay | — | Phase 4 | NOT BUILT | Track kind exists in model; no editor UI |
| 43 | Music track add | — | Phase 4 | NOT BUILT | Audio track kind exists in model; no import-to-audio-track UI |
| 44 | Filters | — | Phase 4 | NOT BUILT | No UI exists |
| 45 | Transitions | — | Phase 4 | NOT BUILT | No UI exists |

## Known silent-failure defects (code audit, 2026-12-25)

1. `ProjectController.applyOp` native branch has no try/catch: a throwing FFI lookup/call (e.g. `NativeProjectHistory.unlimited()`) escapes to the caller.
2. `_runOp` in `main.dart` awaits the op without try/catch; an escaping exception becomes an uncaught error in an unawaited future — invisible to the user.
3. `canUndo`/`canRedo` getters call FFI (`_history ??= unlimited(); _history.canUndo()`) and can throw, including during `build()`.
4. Move left/right return silently when no clip resolves (no `_showError`, unlike Split/Delete).
5. `_importVideo` shows the identical "Loaded:" status whether `appendClip` succeeded or failed.
6. `save()` failure inside `_startExport` is handled, but `Save` button handler awaits without try/catch.
7. `_syncPreviewToPlayhead` swallows all exceptions (preview-only impact).
8. Dart fallback ops were never covered by tests until 2026-12-25 (host tests always found the native library). Verified locally with the library hidden: fallback split/trim/move/delete/undo/redo/save all pass host tests, so the phone failure is in the device native path and/or error propagation, not fallback logic.

## Verified facts ruling out false leads (2026-12-25)

- Release APK `libpro_video_core.so` (arm64 + armeabi) exports all 35 `pro_*` FFI symbols and all 13 JNI symbols (checked with `nm -D` on the exact release artifacts).
- R8 is active in release (obfuscated short class names present) but the `NativeCore` class name and its `native*` method names survive in `classes.dex`, so JNI resolution is intact.
- Release APKs are debug-key signed; test instrumentation with a debug-signed test APK is compatible.
