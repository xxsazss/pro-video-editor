# LICENSES.md

License register for every code library and model weight shipped or evaluated
by pro-video-editor. No component is added without an entry here.

## Policy

- Shipped code must be permissively licensed: MIT, BSD-3-Clause, BSD-2-Clause,
  Apache-2.0, or similar. GPL / AGPL / LGPL and NC-only licenses are rejected.
- Retired or unmaintained libraries are rejected.
- Model weights must grant commercial use and redistribution matching the app's
  distribution. Non-commercial weights are never added.
- Open Wav2Lip weights are excluded by rule; lip sync is only shipped behind a
  verifiably commercial license.
- Sound assets must be documented with source and license.

## Shipped code

| Component | Version | License | Commercial use | Where | Verified by |
|---|---|---|---|---|---|
| Flutter SDK | 3.50.4 | BSD-3-Clause | yes | framework | `flutter/LICENSE` header |
| video_player | 2.14.1 | BSD-3-Clause | yes | preview playback | `LICENSE` in pub cache, Flutter Authors copyright |
| video_player_android | 2.13.0 | BSD-3-Clause | yes | Android playback backend | `LICENSE` in pub cache |
| video_player_avfoundation | 2.12.6 | BSD-3-Clause | yes | iOS playback backend | pub cache (not built here) |
| video_player_platform_interface | 6.9.0 | BSD-3-Clause | yes | plugin interface | pub cache |
| video_player_web | 2.4.0 | BSD-3-Clause | yes | web backend (unused) | pub cache |
| image_picker | 1.2.4 | BSD-3-Clause | yes | gallery import | `LICENSE` in pub cache, Flutter Authors copyright |
| image_picker_android | 0.8.13+26 | BSD-3-Clause | yes | Android import backend | pub cache |
| image_picker_platform_interface | 2.11.2 | BSD-3-Clause | yes | plugin interface | pub cache |

| ffi (Dart) | 2.2.0 | BSD-3-Clause | yes | Dart FFI allocation helpers in `app/lib/native_bridge.dart` | `LICENSE` in pub cache, Dart project authors copyright |

Rust dependencies (all verified in the local crate registry `LICENSE` files
and `Cargo.lock`, 2026-12-25):

| Component | Version | License | Commercial use | Where |
|---|---|---|---|---|
| serde | 1.0.230 | MIT OR Apache-2.0 | yes | project JSON (de)serialization |
| serde_core | 1.0.230 | MIT OR Apache-2.0 | yes | serde runtime core |
| serde_json | 1.0.157 | MIT OR Apache-2.0 | yes | project JSON parsing |
| zmij | 1.0.23 | MIT | yes | float formatting for serde_json |
| itoa | 1.0.19 | MIT OR Apache-2.0 | yes | integer formatting for serde_json |
| memchr | 2.8.4 | Unlicense OR MIT | yes | string search for serde_json |
| proc-macro2 | 1.0.107 | MIT OR Apache-2.0 | yes | derive macro support (build-time) |
| quote | 1.0.47 | MIT OR Apache-2.0 | yes | derive macro support (build-time) |
| syn | 3.0.10 | MIT OR Apache-2.0 | yes | derive macro support (build-time) |
| unicode-ident | 1.0.27 | MIT OR Apache-2.0 OR Unicode-DFS-2016 | yes | derive macro support (build-time) |

C++ dependencies: none (C++17 standard library only). Python runtime
dependencies: none; the AI registry is standard library only.

## Development / CI tooling (not shipped)

| Tool | Version | License | Purpose |
|---|---|---|---|
| pytest | 9.0.3 | MIT | Python tests |
| imageio-ffmpeg | 0.8.2 | BSD-2-Clause | local sample-clip generation only, never bundled |
| ImageIO | 2.37.3 | BSD-2-Clause | transitive of imageio-ffmpeg |
| cargo-ndk | CI-pinned | MIT/Apache-2.0 | Android native build in CI |
| JUnit | 4.13.2 | EPL-1.0 | Android JVM unit tests in CI only, never shipped in the APK |

## Model weights

No model weights are bundled in the APK. On-demand models must be registered
here before download is enabled.

| Model | Role | License | Commercial | Status |
|---|---|---|---|---|
| (none) | - | - | - | no model downloaded or bundled |

## Sound assets

No sound bank is bundled yet. Any future bank entry must record source URL,
license, and author here.

## Known exclusions

- Wav2Lip open weights: excluded by rule.
- GPL / AGPL dependencies: excluded by rule.
- Retired libraries: excluded by rule.
