# Bonus

A small nostalgic snowboarding game written in Zig, compiled to freestanding WebAssembly, and rendered with HTML Canvas 2D. Inspired by [zozlib.js](https://github.com/tsoding/zozlib.js), not a dependency or a port of its code.

## Run locally

Install Zig **0.14.1** and Node.js 22+ with npm. From the repository root:

```sh
npm run dev
```

Open http://localhost:6969. This builds the WASM module and starts the local development server. Re-run `npm run build` after editing Zig source. Refresh your browser to see changes. No Bun, bundler, Raylib, Emscripten, npm dependencies, or backend service required.

| Command | Purpose |
| --- | --- |
| `npm run dev` | Build WASM and serve locally |
| `npm run build` | Compile Zig to `web/game.wasm` |
| `npm start` | Serve an existing build |
| `npm test` | Run JavaScript checks and native Zig tests |
| `npm run test:js` | Run JavaScript checks only |
| `npm run test:zig` | Run native Zig tests only |

## Assets

Place the **unchanged** master PNG at `web/assets/spritesheet.png`, or choose the local PNG using the on-page file picker. The atlas describes all 31 rectangles in the original 1024 x 1568 RGBA sheet; expected SHA-256 is recorded in its metadata. The unchanged master PNG is now tracked in the repository. The game uses deliberately simple placeholder shapes until the sheet is loaded. This repository is public: the footage-derived graphics are not assumed to be licensed for redistribution; confirm rights before redistributing or publishing them further.

## Controls

Left/right or A/D steer; approach ramps to automatically launch a horizontal 360 board grab. R or Space restarts. Keyboard only in this first slice. Collision and scoring are prototype approximations, not original recovered mechanics.

## Layout

- `src/main.zig`: exported WASM init/update/render and imported drawing functions.
- `src/game.zig`: deterministic gameplay, projection, steering, obstacles, ramp and jump state.
- `web/host.js`: browser input, requestAnimationFrame, Canvas drawing, asset loading.
- `web/index.html`: HTML shell.
- `web/assets/atlas.json`: 31 frame IDs and rectangles.
- `web/assets/animations.json`: source-derived pose order; timing estimates.
- `scripts/serve.mjs`: dependency-free local HTTP server with WASM MIME support.
- `package.json`: npm build, start, dev and test commands.
- `tests/atlas.test.mjs`: atlas dimensions, overlap and animation references.

## Roadmap

1. Bootstrap WASM/Canvas ABI, atlas and playable technical slice.
2. Match background silhouette, camera banking and perspective against footage.
3. Calibrate rider pivots, steering animation, obstacle sizes and ramp geometry.
4. Refine jump/grab/spin/flip animation, collision and landing.
5. Reproduce level progression, scoring, HUD and menu; add regression tests and mobile controls.

The first slice is not a faithful finished recreation. Build and browser verification are still required with the pinned Zig compiler.
