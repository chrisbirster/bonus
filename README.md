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

The canonical assets are `web/assets/spritesheet.png` and `web/assets/atlas.json`. The sheet contains 19 non-text graphics, including scenery re-extracted from the second recording. No additional versioned asset files are needed. HUD labels are generated via Canvas text. The repository is public; verify rights to redistribute footage-derived graphics.

## Controls

Left/right or A/D steer. Space jumps; ramps automatically launch a longer horizontal 360 board grab. P toggles pause; R restarts. Downhill speed is 18 world units/sec (2.4x the initial 7.5), subject to tuning. Jump/pause input is edge-triggered. The course has 24 bounded, recycled objects in 12 staggered-depth rows, with varying tree sizes and ramps. The world banks up to approximately 8.6 degrees and follows the rider smoothly; the HUD stays fixed. Mountain contours and flat colors are approximated from the second recording (1:39.1). The score thresholds observed in the second recording are displayed; the complete original scoring and exit behavior remain to be implemented.

## Layout

- `src/main.zig`: exported WASM init/update/render and imported drawing functions.
- `src/game.zig`: deterministic gameplay, projection, steering, obstacles, ramp and jump state.
- `web/host.js`: browser input, requestAnimationFrame, Canvas drawing, asset loading.
- `web/index.html`: HTML shell.
- `web/assets/atlas.json`: 19 non-text frame IDs and rectangles.
- `web/assets/animations.json`: source-derived pose order; timing estimates.
- `scripts/serve.mjs`: dependency-free local HTTP server with WASM MIME support.
- `package.json`: npm build, start, dev and test commands.
- `tests/atlas.test.mjs`: atlas dimensions, overlap and animation references.

## Roadmap

1. Bootstrap WASM/Canvas ABI, atlas and playable technical slice.
2. Initial reference-based mountain silhouette, camera banking, depth projection and denser course implemented; visual calibration remains.
3. Calibrate rider pivots, steering animation, obstacle sizes and ramp geometry.
4. Refine jump/grab/spin/flip animation, collision and landing.
5. Reproduce level progression, scoring, HUD and menu; add regression tests and mobile controls.

The first slice is not a faithful finished recreation. Build and browser verification are still required with the pinned Zig compiler.
