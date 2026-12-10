# Visual reference — chase camera overhaul

Source: user-provided side-by-side screen recording, December 8 2026 at 3:21:23 PM. 46.70 seconds, 1910 x 1044 encoded pixels, 60 fps. The original YouTube gameplay is on the left; the local implementation is on the right. Sampled frames at 4, 10, 16, 22, 28, 34 and 40 seconds; additional overview at 3-second intervals. Measurements below are approximate visual bounds in a resized 1639 x 896 comparison frame, not original engine parameters.

| Observation | Reference | Implication |
| --- | --- | --- |
| At 10 s, original game width ~815 px; leaning rider x~395–612, y~535–725 (partly cut off at bottom HUD) | 217 px (~27% width), board near bottom | Close chase camera; allow foreground clipping |
| At 16 s, local neutral rider x~1149–1250, y~534–685, local game width ~824 px | 101 px (~12% width), height ~151 px | Increase standing height and normalize pose sizes |
| At 16 s, original horizon near y~480, playfield y~210–726 | About 52% down the visible snow/sky region | Keep horizon around mid-field, not at top |
| At 16 s, local ramps retain same slant despite differing horizontal positions | Baked sprite angle | Use projected wedge geometry |
| At 10 s, large original tree extends off left edge; local objects mostly smaller and farther from edges | Foreground scale and lateral coverage | Larger trees and camera-relative projection |
| Original and current runs are not synchronized and are at different levels | No frame-by-frame physical speed claim | Calibrate speed separately |

## Initial camera parameters

Eye height 1.55, follow distance 2.6, vertical FOV 69 degrees, downward pitch 5 degrees; horizontal gameplay coordinates map to 2.3 world units. Principal point (400, 300) in an 800 x 550 logical viewport. These are design estimates, not recovered constants. The renderer projects board position near y=490 and a 1.5-unit standing rider to about 225 logical pixels tall. The low board position is deliberate. HUD stays fixed during banking.

Ramp lip height 0.35, length 1.5, lateral half-width 0.23 in gameplay coordinates. The visible lip is the collision launch plane. The original PNG remains untouched. The ramp surface and border are drawn from world-space vertices, clipped at the camera near plane.

## Acceptance checklist

- [x] Inspect original and current comparison video and record representative measurements.
- [x] Implement height-aware perspective, near clipping and world-space sizes.
- [x] Render geometric ramp and climb the incline before takeoff.
- [x] Keep canonical assets, controls and npm workflow.
- [ ] Measure 20–30 individually annotated frames and reference obstacle approach times.
- [ ] Compare real rebuilt browser frames with the recording; tune the camera and rider pivots.
- [ ] Improve natural obstacle distribution and ground-aligned rock rendering.
- [ ] Add interactive camera tuning, fixed-step simulation and frame-rate acceptance checks.
- [ ] Run Zig tests, build WASM and play through ramps on left/center/right.

## December 9 comparison — width, steering and obstacle proportions

The 38.999-second recording is 3820 x 2088 at 60 fps. Thirteen samples at roughly three-second intervals were inspected. In the resized 1200 x 656 frame around 1.5 s, the original player occupies x~390–530 of a ~536-pixel-wide game view, while the local player occupies x~850–949 of a ~538-pixel-wide view. At approximately 15–17 s, the original has a wider apparent distribution of obstacles and the local scene shows prominent near stumps/ice. These are different runs and poses, not synchronized physical measurements. Wipeout is visible multiple times in the local run; exact keypress timing cannot be recovered from the video.

Tuning pass: lateral bounds ±1.4 (formerly ±1), steering speed 2.35 (1.45), response 18 (10), camera follow 0.64 (0.88), staggered object depths, 1.55x scenery spread, 9-unit segments (6), and smaller ice/stump dimensions. Retain the previous larger trees and chase-camera optical parameters. Normal jump 0.70 s (0.55), peak 85/145 units (70/145), and a 75 ms low-obstacle input grace interval. The timing is an arcade accessibility choice, not original measured mechanics. Full height-aware collision remains deferred. Test against new local gameplay before further tuning.

### Viewport calibration

The reference game occupies about 536 x 402 pixels in the resized comparison (~4:3); the previous local canvas is 538 x 370 (~800:550). The reference header is ~39 px and footer ~28 px. Restore a 4:3 logical viewport (800 x 600), top HUD 58 px and bottom HUD 42 px. Keep the camera distance, eye height and FOV unchanged; adjust its principal point to (400,347) and viewport height to 600 so the board remains near the lower edge. These choices are initial calibration, not exact original renderer parameters.

### Wider, less crowded slope — follow-up tuning

Increase lateral bounds to ±2.2, steering speed to 3.1, steering response to 20, and reduce base camera follow to 0.42 and response to 10. Limit camera-relative lateral offset to 0.68 grounded / 0.60 airborne to keep board framing safe near edges. Reduce object pool to 16 in eight 14-unit segments, start at depth 18, extend draw distance to 128, and spread scenery by 2.4 (ramps retain their prior lateral placement). These are tuning choices requested after playtesting; sprite dimensions, jump physics, HUD and downhill velocity are unchanged. Verify the new feel in a real browser.

### Larger scenery and stronger banking — playtest adjustment

Increase both rendered tree dimensions and stump dimensions by 50%, and both ice/boulder dimensions by 75%, relative to the immediately preceding build. Double maximum world bank from 0.15 to 0.30 radians (about 8.6 to 17.2 degrees). Preserve the existing bank response, HUD, camera distance, widened playable field, object density, downhill speed, jump behavior and collision radii. Keeping collision radii unchanged deliberately avoids making the game harder while visual proportions are tuned. Browser visual acceptance remains pending.

## Gameplay implementation follow-up

Implemented configurable height-aware clearance for boulders and stumps, swept tree trunk contact, buffered jumps, 120 Hz fixed simulation, seeded recycled course variation, six centered score-gated exits, local high scores, original synthesized effects, title/help/wipeout/completion screens, snow spray, crash pose rotation, keyboard and touch controls, and F3 collision guides. These are recreation choices; exact original scoring/exit behavior, dedicated tail-grab art, original audio and frame matching remain unverified. Preserve current tuning defaults and original canonical atlas. Native and real WASM tests are defined; actual build/browser acceptance is pending.

### Original gameplay clarification from the player

Boulder jumps and ramps support the same tricks. Grounded boulder contact ends the run; jumping after contact cannot rescue it. Shared trick requests now include 720 on normal jumps when time permits, and ramp takeoff-frame input is accepted. Existing ramp air bonus and the stump grace interval are retained as prototype choices, not confirmed original rules. No changes to field edges or scenery assets.

## December 9 animation overhaul (first fidelity slice)

Reference: Screen Recording 2026-12-09 at 12.30.46 PM.mov. At ~97.5–98.75 s, the two inversion cycles culminate in the arms-raised frame by 98.75; the existing atlas has the arms-raised ride_center pose. Prior audit measured approximately 0.63–0.75 s for visible spins. Calibrate spin to 0.65 s, flip to 0.60 s, double spin to 1.20 s, double flip + generic grab to 1.25 s. These are estimates, not recovered constants. Add 80 ms takeoff and settling, 350 ms scored landing recovery. Early move selection allows longer flight for both ramp and Space takeoffs; late requests cannot extend flight. Longer jumps increase apex up to 30%. Use common source-pixel scale and a body-centered pivot for flips. Retain scoring (including provisional ramp bonus) and world camera for subsequent fidelity slices. B selects the new combination using existing art; dedicated tail-grab frame remains missing. No canonical sprite changes.

## Gameplay fidelity slice 2

Based on the prior Dec 9 audit: use observed base awards 1000 spin / 1500 flip / 300 grab / 3000 double flip-grab; remove the unsupported 2500 ramp bonus. Streaks of same-category landings up to 5x are provisional (exact original trigger/reset unknown). Automatic transitions at 30k/70k/120k/170k/220k/260k/300k/350k/430k; level 7's 300k is an estimate. Level 10 has no limit. Continuous score uses 16/sec except level 9 (1600/sec estimated from original HUD deltas); exact rate mechanism unknown. Level 9 forest and level 10 open mixed slope reflect observed terrain; intermediate level profiles are provisional. Keep near obstacles stable during transitions. Bank about projected board contact and counter-rotate rider art, shift board up 12 logical pixels to avoid HUD clipping, accelerate steering reversal. Preserve canonical atlas and F2 defaults. Automated tests cover scoring, progression, course profiles, and WASM draw anchors. Actual original vs new browser playback still needs comparison.

### Player control clarification

The blue ice mound is the boulder. Original play uses Space and steering direction rather than dedicated trick keys. Neutral Space selects a backflip; left/right plus Space selects a directional spin. Grounded boulder contact wipes out, and active jumping permits the same moves as a ramp. The implementation retains automatic ramp launch, and selects a single flip/360 by default; original advanced-combination selection is not recovered. No artwork was modified.
