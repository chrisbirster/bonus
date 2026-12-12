# Legacy comparison with bonus.mkv

The reference is a 1440 × 1080, 30 fps recording. Times below are seconds from the start. Keep the video local. The code uses a 120 Hz simulation, so timings between displayed frames are estimates.

| Time | Evidence | Implementation |
| --- | --- | --- |
| 1–10 | Moving snow, no rider, click or Space prompt | Browser preview coasts without score or collisions |
| 10–15 | Level 1 banner, 32 points at 12 s and 64 at 14 s | Five-second banner, 16 points per second |
| 13.8–14.4 | Diagonal board, overhead, inverted, board base, raised arms | Backflip, 1,500 |
| 17–25 | Jump, spin, spin, flip, flip, spin award 3,000, 2,000, 3,000, 6,000, 7,500, 6,000 | A single chain across moves |
| 39–42 and 88–90 | Level exit at 6×, next landing 2× | Carry one link across an exit |
| 74–76 | Spin 8× for 8,000 then Huge 720 at 9× for 22,500 | 720 earns 2,500, distinct from two independent 360s |
| 97.6–98 | Diagonal board, Tail Grab 1× for 300 | Tail grab reuses the diagonal pose |
| 125 | Level 7 exit reads 300,000 | Confirms previous interpolation |
| 167–169 | Crouch, Edge Grab 4× for 2,000, double backflip to tail grab 5× for 15,000 | Edge grab 500, combo 3,000 |
| 185–215 | Forest score increases from 376,370 to 424,370 | 1,600 points per second |
| 284.4–286.6 | 506,025 freezes, rider drops away, snow keeps moving, prompt returns | Wipeout and restart |

## Play controls

Hold the modifier and tap Space on approach. Left or right also steers. Touch buttons support the same combinations.

| Modifier | Straight | With left or right |
| --- | --- | --- |
| None | Backflip | 360 Spin |
| Up | Double Backflip to Tail Grab | Huge 720 |
| Down | Tail Grab | Edge Grab |

The video has no input track. These bindings, 450 ms approach tolerance, 2.5 s chain timeout, 9× ceiling and the choice of praise word are reconstruction decisions. The generated course, camera, collision shapes, audio triggers and trajectories are approximations. The source does not reveal the original random seed, hidden sprites or full sound bank.

## Media

Seven hand-masked sprite crops replace frames 4–9 and 11 in place. Each source time is in the atlas. The extraction used FFmpeg to scale the video to 800 × 600 and crop 480 × 304 at (200,270), then polygon masks and resampling to the existing frame rectangles. Other poses, scenery and effects retain their earlier sources. Audio uses isolated 12.35–13.23 and 14.14–14.62 second intervals, high-pass filtered at 35 Hz and faded at the edges, as mono 22,050 Hz WAV. Repeated sounds during the forest and aerial sequences suggest steering and flight cues.

Run `npm test` for the mixed score sequence, per-move landings, HUD labels, crash and preview checks. Run `npm run test:browser` for keyboard chords on both web launchers and pose comparisons against the earlier reference. These tests use synthetic inputs.
