# Bonus

A small nostalgic snowboarding game written in Zig, compiled to freestanding WebAssembly, and rendered with HTML Canvas 2D. Inspired by [zozlib.js](https://github.com/tsoding/zozlib.js), not a dependency or a port of its code.

## Run locally

Install Zig **0.14.1** (the initial target toolchain) and optionally Bun. From the repository root:

```sh
zig build-exe src/main.zig -target wasm32-freestanding -O ReleaseSmall -fno-entry -rdynamic -femit-bin=web/game.wasm
bunx serve web
```

Alternatively serve with `python3 -m http.server 6969 --directory web`. Open the URL printed by the server. Do not open index.html using file://. No bundler, npm install, Raylib, Emscripten, or backend required.

Run native tests: `zig test src/game.zig`. Validate atlas and host JavaScript: `node --test tests/atlas.test.mjs` and `node --check web/host.js`.

## Assets

Place the **unchanged** master PNG at `web/assets/spritesheet.png`, or choose the local PNG using the on-page file picker. The atlas describes all 31 rectangles in the original 1024 x 1568 RGBA sheet; expected SHA-256 is recorded in its metadata. The binary is not included in this commit. The game uses deliberately simple placeholder shapes until the sheet is loaded. This repository is public: the footage-derived graphics are not assumed to be licensed for redistribution; confirm rights before committing or publishing them.

## Controls

Left/right or A/D steer; approach ramps to automatically launch a horizontal 360 board grab. R or Space restarts. Keyboard only in this first slice. Collision and scoring are prototype approximations, not original recovered mechanics.

## Layout

- `src/main.zig`: exported WASM init/update/render and imported drawing functions.
- `src/game.zig`: deterministic gameplay, projection, steering, obstacles, ramp and jump state.
- `web/host.js`: browser input, requestAnimationFrame, Canvas drawing, asset loading.
- `web/index.html`: HTML shell.
- `web/assets/atlas.json`: 31 frame IDs and rectangles.
- `web/assets/animations.json`: source-derived pose order; timing estimates.
- `tests/atlas.test.mjs`: atlas dimensions, overlap and animation references.

## Roadmap

1. Bootstrap WASM/Canvas ABI, atlas and playable technical slice.
2. Match background silhouette, camera banking and perspective against footage.
3. Calibrate rider pivots, steering animation, obstacle sizes and ramp geometry.
4. Refine jump/grab/spin/flip animation, collision and landing.
5. Reproduce level progression, scoring, HUD and menu; add regression tests and mobile controls.

The first slice is not a faithful finished recreation. Build and browser verification are still required with the pinned Zig compiler.
