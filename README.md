# Bonus

A small nostalgic snowboarding game written in Zig with a shared Raylib API and a freestanding WebAssembly target that imports Raylib functions implemented by HTML Canvas 2D. Inspired by [zozlib.js](https://github.com/tsoding/zozlib.js), not a dependency or a port of its code.

## Run locally

Install Zig **0.16.0** (the current local target; 0.14.1 is the original target) and Node.js 22+ with npm. From the repository root:

```sh
npm run dev
```

Open http://localhost:6969. This builds the WASM module and starts the local development server. Re-run `npm run build` after editing Zig source. Refresh your browser to see changes. The browser build requires no native Raylib installation, Emscripten, Bun, bundler, npm dependencies, or backend service. The native build links actual system Raylib.

| Command | Purpose |
| --- | --- |
| `npm run dev` | Build WASM and serve locally |
| `npm run build` | Compile Zig to `web/game.wasm` |
| `npm start` | Serve an existing build |
| `npm test` | Run JavaScript, native Zig and WASM smoke tests |
| `npm run test:wasm` | Build and exercise the real WASM binary in Node |
| `npm run test:js` | Run JavaScript checks only |
| `npm run test:zig` | Run native Zig tests only |

## Assets

The canonical assets are `web/assets/spritesheet.png` and `web/assets/atlas.json`. The sheet contains 19 non-text graphics, including scenery re-extracted from the second recording. No additional versioned asset files are needed. HUD labels are generated via Canvas text. The repository is public; verify rights to redistribute footage-derived graphics.

## Controls

Enter or Space starts from the title screen; Esc returns to menu. Left/right or A/D steer. Space selects a trick only within 450 ms of a reachable blue boulder or ramp: neutral Space performs a backflip; Left/Right + Space performs a directional spin. Empty snow and early or misaligned presses do not launch tricks. The 450 ms window is provisional. This applies equally to the blue ice-mound boulder (atlas `ice_mound`, sprite 14) and ramps. Space on approach arms the chosen move; the rider launches only when crossing the boulder center or ramp lip. Reaching a ramp lip without Space retains an unscored automatic launch. P toggles pause; R restarts. Steering is captured at the Space press, including on touch controls. Successful landings award points and briefly hold the arms-raised pose. Separate trick keys are removed from the normal game; deterministic replay inputs retain explicit 720, grab and double-flip sequences for testing. The exact original rules for selecting those longer tricks are not yet known. Downhill speed is 18 world units/sec (2.4x the initial 7.5), subject to tuning. Jump/pause input is edge-triggered. The default course uses 16 bounded object slots in eight 14-unit segments. Seeded recycled rows vary position, obstacle type and optional empty slots; later levels fill more slots. Initial rows retain the familiar layout. Lateral bounds are ±2.2; the measured camera-follow default is 96% to stabilize the on-screen rider while keeping full world-space carving; lower values are available in F2. Normal jumps last 0.70 s. Boulder contact while grounded ends the run immediately; jump before contact or steer around it. A late Space press cannot recover a boulder wipeout. Stumps retain a 75 ms late-jump allowance. Tree hits remain immediate even while airborne. An active jump clears a blue boulder at contact; stumps check physical jump height with a short takeoff allowance. The world banks up to approximately 17.2 degrees and follows the rider smoothly; the HUD stays fixed. Mountain contours and flat colors are approximated from the second recording (1:39.1). Score thresholds now advance through ten levels automatically; level 10 is unlimited. Level 7 uses a provisional 300,000 threshold and exact transition behavior remains unverified.

## Developer tuning (F2)

Press F2 or click Tune to open the live settings panel. Adjust scenery scales, bank angle, playable width, lateral and downhill speed, object count (4–40), normal jump duration and camera follow. Reset defaults applies the reference-calibrated camera follow (96%); prior saved tuning remains until explicitly reset. Scales are relative to the previous unscaled base (1.5x tree/stump, 1.75x boulder). Object count refreshes course layout without resetting score; jump duration applies to the next jump. Click Play to return keyboard focus while the panel stays open. Reset restores defaults; Save locally persists settings in this browser; Copy JSON exports the current values. R restarts the game without resetting tuning. Collision radii remain unchanged in this slice. All gameplay parameters are validated by Zig.

## Chase camera and ramp geometry

The 800 x 600 logical Canvas matches the original 4:3 viewport. World banking pivots around the projected board contact; the rider counter-rotates the world bank while preserving the same anchor. Faster reversals and independent lean improve carving. The perspective camera in `src/camera.zig` models eye height, following distance, vertical field of view and pitch. Defaults are calibrated as a starting point from the side-by-side recording. Ramps are projected polygons with red borders, near-plane clipping and a raised launch lip; the atlas ramp is retained as reference only. Trees and other obstacles use explicit world dimensions rather than nominal pixel widths. See [visual reference](docs/VISUAL-REFERENCE.md) for measurements and remaining acceptance checks.

## Runtime and presentation

The host steps Zig at 120 Hz independently of rendering and retains key edges until consumed. F3 toggles collision guides. The title/help, pause and wipeout screens support restart and return to menu. Best score is stored locally (including tuned runs). Web Audio synthesizes snow/carving, jump, landing, wipeout, scoring and level-transition effects; mute and volume are available. No original audio or menu graphics were recovered, so these are original approximations.

## Trick scoring

Completed rotations earn 1,000 points per full spin, flips 1,500, grabs 300, and the double-backflip-to-grab combination 3,000. Ramps and Space jumps share the same rewards; the unsupported ramp bonus is removed. Consecutive successful landings in the same trick category increase the multiplier from 1 to 5, a provisional interpretation of the footage. Continuous survival scoring is 16 points/sec (1,600 in the level 9 forest, estimated from score deltas). Points are awarded on safe landings. Exact streak resets and rates remain unverified.

## Layout

- `src/main.zig`: exported WASM init/update/render and imported drawing functions.
- `src/config.zig`: bounded live tuning settings and stable WASM IDs.
- `web/tuning.js`: developer panel and JSON/local storage.
- `src/camera.zig`: height-aware perspective projection and near-plane clipping.
- `src/render/ramp.zig`: ramp dimensions, incline lift and projected faces.
- `src/course.zig`: bounded deterministic variation for recycled segments.
- `web/clock.js`, `web/audio.js`, `web/scores.js`: fixed clock, synthesized effects and best score persistence.
- `src/collision.zig`: obstacle height, jump clearance and contact rules.
- `src/level.zig`: automatic score progression and unlimited level 10.
- `src/scoring.zig`: observed base rewards, provisional streaks and fractional survival scoring.
- `src/player/physics.zig`: shared flight timing and trajectory.
- `src/player/animation.zig`: takeoff, trick, landing, celebration and wipeout pose state.
- `src/tricks.zig`: bounded trick sequence, frame selection, landing score and tests.
- `src/game.zig`: deterministic gameplay, projection, steering, obstacles, ramp and jump state.
- `web/host.js`: browser input, requestAnimationFrame, Canvas drawing, asset loading.
- `web/index.html`: HTML shell.
- `web/assets/atlas.json`: 19 non-text frame IDs and rectangles.
- `web/assets/animations.json`: source-derived pose order; timing estimates.
- `scripts/serve.mjs`: dependency-free local HTTP server with WASM MIME support.
- `package.json`: npm build, start, dev and test commands.
- `tests/atlas.test.mjs`: atlas dimensions, overlap and animation references.

## Roadmap

The main gameplay systems are implemented as a reconstruction, not a verified exact port. Remaining fidelity work: reference-frame and browser validation, authentic animation poses (including a dedicated tail grab), original scoring and exit rules, snow-aligned rock geometry, and original title/audio comparison. Tree collision uses swept trunk volumes; low obstacles retain a center-crossing clearance check. Only stumps have a post-contact grace window. Touch controls are available on coarse-pointer devices.

1. Bootstrap WASM/Canvas ABI, atlas and playable technical slice.
2. Initial reference-based mountain silhouette, camera banking, depth projection and denser course implemented; visual calibration remains.
3. Calibrate rider pivots, steering animation, obstacle sizes and ramp geometry.
4. Initial 360/720, flip, generic grab, queued combos and landing scoring implemented; visual and mechanical calibration remains.
5. Reproduce level progression, scoring, HUD and menu; add regression tests and mobile controls.

Native build and real-browser verification are required before release. Confirm rights to the source-derived graphics before publishing a hosted game.

## Side-by-side gameplay validation

Open http://localhost:6969/validation.html after `npm run dev`. Load the original recording from disk, select a scenario, adjust the reference start, and play/step/scrub the synchronized comparison. Export JSON to share telemetry. The video stays local. `npm run test:gameplay` runs isolated deterministic WASM regressions; see [validation guide](docs/GAMEPLAY-VALIDATION.md).

For `npm run test:browser`, install Google Chrome or Chromium. The runner detects Chrome on PATH and macOS application bundles. For a custom install, use `CHROME_BIN="/path/to/chrome" npm run test:browser`.

## Jump timing lab

Open http://localhost:6969/timing.html after rebuilding. Sweep Space presses from 1200 ms before contact to 200 ms after, see the real WASM replay and lateral collision line, or practice at slow speed. Adjust obstacle offset, speed, duration and scale or load saved tuning. Blue ramp cells mean a manual jump rather than a ramp launch. `npm test` checks timing outcomes against actual WASM. The lab is isolated; no changes to hit radii or collision rules.

Developer hitbox overlay: press F3 or enable Green hitbox outlines in F2. Dashed green outlines show sprite rectangles, solid green marks actual tree footprints and low-obstacle/ramp contact lines, and the small square marks the rider's ground collision point. The marker has no collision radius. Ramp surface and low-object height guides are visual aids; contact is evaluated by the engine, not overlapping artwork rectangles.

## Native Raylib build (macOS / Linux)

Install Raylib and pkg-config (macOS: `brew install raylib pkg-config`). From the repository root, run `npm run dev:native`. `npm run build:native` compiles without opening a window. `npm run test:native` renders six frames in a native Raylib window and exits. The shared Zig engine and drawing calls are selected at compile time by `src/render/api.zig`: native uses `raylib_backend.zig` and real Raylib C API calls; freestanding WASM uses `web_api.zig` imports implemented by `web/renderer.js`. The native target currently offers live gameplay, Space/steering, P/R and F3 outlines; browser-only menus, audio, tuning UI, local high scores and replay pages remain web host features. The native HUD uses Raylib text. No full Raylib API or Emscripten runtime is shipped to the browser. Existing gameplay and collision rules are unchanged.

## Zozlib-style Zig Raylib API

Game code imports `src/raylib.zig` and uses normal Raylib function signatures. The desktop target binds system Raylib; the web target uses `src/raylib_web.zig` to translate struct arguments into an explicit pointer ABI in linear memory. `web/raylib.js` provides the matching Raylib-named WASM imports, texture handles, keyboard state and frame lifecycle. It is independent of Bonus. `InitGame`, `GameFrame`, and `CloseGame` are the generic lifecycle exports. `src/raylib_demo.zig` is an independent example, built by npm run build:demo and served at /raylib-demo.html. The runtime is a subset, not full ABI compatibility with arbitrary C/Raylib builds: assets must be preloaded and registered by path; only point filtering and white RGB texture tint with alpha are supported. The Bonus HTML shell still owns menu, audio, saved tuning and the fixed-step live input adapter (for exact edge capture); replay tools use deterministic update/render exports. Native and web now share the Zig presentation helpers and HUD; the web adapter only observes rider textures for validation. No gameplay constants or canonical assets changed.

Try the generic runtime directly at http://localhost:6969/raylib-runner.html (Bonus via InitGame/GameFrame/CloseGame, no Bonus host) or http://localhost:6969/raylib-demo.html (independent square demo). For another game, import `runRaylib` from `web/raylib.js` and call it with a canvas, WASM URL, and optional preloaded texture path/URL pairs. The launcher owns instantiation, frame scheduling, and keyboard state; the game owns its exported lifecycle. Browser CI exercises the independent demo's real keyboard movement and the generic Bonus launcher as well as the full developer shell. The missing-spritesheet case now waits for a valid asset instead of drawing placeholder art.

Space timing: the provisional approach window is now 450 ms (was 200 ms), and a reachable but not yet aligned obstacle can be armed. Actual center/lip overlap is still mandatory for takeoff. F3 shows SPACE WINDOW OPEN, ARMED, or AIRBORNE. The generic Raylib runner retains quick arrow/Space chords through frame boundaries; this is frame-level pressed-edge handling, not an ordered native keyboard event history. The ordinary gameplay shell retains its exact keydown snapshot. Empty snow cannot launch tricks. Collision radii and sprite sizes are unchanged.
