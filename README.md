# Pro Video Editor (Mobile-First Studio)

A high-performance, selection-based native Android video editor combining **Alight Motion**-style keyframe/Bezier motion with **CapCut Pro**-level AI tools.

## Core Rule: Selection-Based Processing (`0.5s - 5.0s`)
All pro effects run strictly on user-selected `0.5s - 5.0s` segments to keep mobile compute, battery, and memory lightweight.

## 5 Pro AI Features
1. **Image-to-Motion / Character Puppeteer:** 2D/2.5D mesh warping (`HeadNod`, `EyeBlink`, `HairWind`, `Breathing`) driven by Bezier curves.
2. **Smart Rotoscoping:** Alpha matte edge feathering + behind-subject `Glow`, `Motion Trail`, and `B&W BG`.
3. **AI Voice & Dubbing Studio:** Voice tone DSP (`RadioWarm`, `StudioCrisp`, `DramaticDeep`) + RMS Lip-Sync aperture.
4. **Outpainting / Scene Fill:** `16:9 <-> 9:16` mirrored edge extension without subject stretching.
5. **AI Sound Foley & Ambience:** Motion-energy cue detection (`Impact`, `Swipe`, `Footstep`, `Rain`).

## Step 12: Real Video Preview (Low-End → High-End)
The preview area plays real footage instead of painted placeholders, and it adapts to the device:
- **Real playback:** `video_player` (ExoPlayer on Android, AVFoundation on iOS) renders the imported clip, or the bundled `assets/sample_clip.mp4` (3 s, 640×360, H.264 Baseline + AAC) on first launch.
- **Real import:** the Import button opens the system gallery via `image_picker`.
- **One timeline of truth:** the playhead, timeline and export sheet follow the decoder position; tapping or dragging the timeline seeks the video.
- **Device tiers:** `DeviceTier` is auto-detected from the core count and screen width (and can be toggled from the app bar). Low-end phones skip the blur/glow mask filters and heavy overlay passes so playback stays smooth; high-end phones render everything.
- **Graceful fallback:** when the plugin is unavailable (widget tests, desktop) the editor keeps the painted preview instead of crashing.

## Multi-Language Architecture
- **Flutter (Dart) `app/`:** Native Android GPU UI, real video preview, Multi-Track Timeline with seek, Bezier Curve Editor, and Playback.
- **Rust `src/`:** Core timeline math, keyframe interpolation, Puppeteer rig, Audio DSP, Foley detector, and C-ABI FFI (`libpro_video_core.so`).
- **C++17 `native/`:** Pixel-level alpha edge refinement and outpainting border fill (16:9 ↔ 9:16 mirror extension).
- **Python `ai_models/`:** Ultra-lightweight on-device INT8 model registry (~78 MB total).
