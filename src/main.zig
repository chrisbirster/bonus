const std = @import("std");
const game = @import("game.zig");
const rl = @import("raylib.zig");
const presentation = @import("render/raylib_backend.zig");
const tricks = @import("tricks.zig");
const config = @import("config.zig");
const camera = @import("camera.zig");
const ramp = @import("render/ramp.zig");
const collision = @import("collision.zig");
const animation = @import("player/animation.zig");
const telemetry = @import("debug/telemetry.zig");

// Shared drawing interface: native Raylib or freestanding browser imports.
const draw = @import("render/api.zig");
const debug_begin = draw.debug_begin;
const debug_end = draw.debug_end;
const debug_line = draw.debug_line;
const rect = draw.rect;
const world_begin = draw.world_begin;
const world_end = draw.world_end;
const path_begin = draw.path_begin;
const path_point = draw.path_point;
const path_fill = draw.path_fill;
const sprite = draw.sprite;
const hud = draw.hud;
const trick_text = draw.trick_text;
const rider_sprite = draw.rider_sprite;

var state: game.Game = .{};

const Sprite = enum(u32) {
    ride_right = 0, ride_center = 1, ride_left = 2,
    ride_hard_right = 3, grab_back = 4, grab_front = 5,
    grab_side_left = 6, grab_side_right = 7,
    flip_overhead = 8, flip_inverted = 9, flip_diagonal = 10, flip_board_base = 11,
    tree_large = 12, tree_small = 13, ice_mound = 14, stump = 15, ramp = 16, shadow = 17, snow_spray = 18,
};

fn billboard(cam: camera.Camera, id: Sprite, x: f32, z: f32, w: f32, h: f32) void {
    const p = cam.project(.{ .x = x, .y = 0, .z = z }) orelse return;
    const top = cam.project(.{ .x = x, .y = h, .z = z }) orelse return;
    sprite(@intFromEnum(id), p.x, p.y, w * p.pixels_per_unit, p.y - top.y);
}

fn drawObject(cam: camera.Camera, o: game.Object) void {
    if (!o.enabled or o.z < -2 or o.z > game.max_depth) return;
    switch (o.kind) {
        .tree => billboard(cam, .tree_large, o.x, o.z, 2.1275 * state.settings.tree_scale, 2.024 * state.settings.tree_scale),
        .small_tree => billboard(cam, .tree_small, o.x, o.z, 1.0925 * state.settings.tree_scale, 1.127 * state.settings.tree_scale),
        .ice => billboard(cam, .ice_mound, o.x, o.z, 1.0 * state.settings.boulder_scale, 0.265 * state.settings.boulder_scale),
        .stump => billboard(cam, .stump, o.x, o.z, 0.52 * state.settings.stump_scale, 0.283 * state.settings.stump_scale),
        .ramp => ramp.draw(cam, o.x, o.z),
    }
}

fn drawNearLowObstacles(cam: camera.Camera) void {
    if (state.air <= 0) return;
    for (state.activeObjects()) |o| {
        if (o.z < 0 and (o.kind == .ice or o.kind == .stump)) drawObject(cam, o);
    }
}

fn drawRider(cam: camera.Camera) void {
    const floor = cam.project(.{ .x = state.x, .y = 0, .z = 0 }) orelse return;
    const elevation = state.riderElevation();
    const board = cam.project(.{ .x = state.x, .y = elevation, .z = 0 }) orelse return;
    const head = cam.project(.{ .x = state.x, .y = elevation + 1.5, .z = 0 }) orelse return;
    const shadow_scale = @max(0.55, 1 - elevation * 0.30);
    sprite(@intFromEnum(Sprite.shadow), floor.x, floor.y - 5, floor.pixels_per_unit * 0.95 * shadow_scale, floor.pixels_per_unit * 0.18 * shadow_scale);
    if (state.air <= 0 and !state.crashed and @abs(state.steer) > 0.15) {
        const spray = @abs(state.steer);
        sprite(@intFromEnum(Sprite.snow_spray), floor.x - state.steer * 32, floor.y - 2, floor.pixels_per_unit * (0.45 + spray * 0.8), floor.pixels_per_unit * 0.12);
    }
    const pose = state.animation_state.pose(state.air, state.sequence, state.steer, state.crashed, state.crash_time);
    const standing_height = board.y - head.y;
    if (pose.center_pivot) {
        // The original flip silhouettes turn around a low, nearly stable
        // screen-space body center. Keep calibrated pose offsets,
        // but lift the whole body with the launch trajectory.
        const offsets = [_]f32{ 125, 147, 141, 114 };
        const pose_height = animation.source_heights[pose.id] * 1.17;
        const pose_width = animation.source_widths[pose.id] * 1.17;
        const flight_lift = @min(32, @max(0, floor.y - board.y) * 0.25);
        const dy = -offsets[pose.id - 8] + pose_height * 0.5 - flight_lift;
        // Undo world bank on the anchor so the body center is stable.
        // rider_sprite already counter-rotates the image.
        rider_sprite(pose.id, floor.x + dy * @sin(state.bank), floor.y + dy * @cos(state.bank), pose_width, pose_height, pose.lean);
    } else {
        const pose_height = standing_height * pose.scale;
        const pose_width = pose_height * animation.source_widths[pose.id] / animation.source_heights[pose.id] * pose.width_factor;
        rider_sprite(pose.id, board.x, board.y, pose_width, pose_height, pose.lean);
    }
}

var accumulator:f32=0;
var pending_edges:u32=0;
pub export fn InitGame() u32 {
    rl.InitWindow(800,600,"Bonus - Zig + Raylib");
    rl.SetTargetFPS(60);
    if(!presentation.load())return 0;
    accumulator=0;pending_edges=0;init();
    return 1;
}
pub export fn CloseGame() void { presentation.unload();rl.CloseWindow(); }
pub export fn set_best(value:u32) void { presentation.setBest(value); }
// Standard Raylib frame entry point. Replay tools can still use update/render
// to reproduce exact fixed-step input traces independently of wall time.
pub export fn GameFrame() void {
    var held:u32=0;
    if(rl.IsKeyDown(rl.KEY_LEFT) or rl.IsKeyDown(rl.KEY_A))held|=1;
    if(rl.IsKeyDown(rl.KEY_RIGHT) or rl.IsKeyDown(rl.KEY_D))held|=2;
    if(rl.IsKeyPressed(rl.KEY_SPACE)){
        // A quick arrow/Space chord can be released between rendered frames.
        // Raylib's pressed edges retain those taps even when IsKeyDown is false.
        var direction=held;
        if(direction==0){
            if(rl.IsKeyPressed(rl.KEY_LEFT) or rl.IsKeyPressed(rl.KEY_A))direction|=1;
            if(rl.IsKeyPressed(rl.KEY_RIGHT) or rl.IsKeyPressed(rl.KEY_D))direction|=2;
        }
        pending_edges=(pending_edges & (game.restart | game.pause)) | game.jump | tricks.direction_captured | (direction<<10);
        if (rl.IsKeyDown(rl.KEY_UP) or rl.IsKeyPressed(rl.KEY_UP)) pending_edges |= tricks.up;
        if (rl.IsKeyDown(rl.KEY_DOWN) or rl.IsKeyPressed(rl.KEY_DOWN)) pending_edges |= tricks.down;
        if (state.crashed) pending_edges |= game.restart;
    }
    if(rl.IsKeyPressed(rl.KEY_R))pending_edges|=4;
    if(rl.IsKeyPressed(rl.KEY_P))pending_edges|=16;
    if(rl.IsKeyPressed(rl.KEY_F3))_=toggle_debug();
    accumulator+=@min(rl.GetFrameTime(),0.05);
    while(accumulator>=1.0/120.0){update(1.0/120.0,held|pending_edges);pending_edges=0;accumulator-=1.0/120.0;}
    render();
}
pub export fn init() void {
    state = .{};
}

export fn get_tuning(id: u32) f32 {
    const key = config.Key.fromId(id) orelse return 0;
    return state.settings.get(key);
}
export fn set_tuning(id: u32, value: f32) f32 {
    const key = config.Key.fromId(id) orelse return 0;
    var settings = state.settings;
    settings.set(key, value);
    state.applySettings(settings);
    return state.settings.get(key);
}
export fn reset_tuning() void {
    state.applySettings(.{});
}
pub export fn update(dt: f32, keys: u32) void {
    state.update(dt, keys);
}

export fn take_events() u32 {
    const events = state.events;
    state.events = 0;
    return events;
}

pub export fn toggle_debug() u32 {
    state.debug_draw = !state.debug_draw;
    return @intFromBool(state.debug_draw);
}
export fn is_riding() u32 {
    return @intFromBool(!state.crashed and !state.paused and state.air <= 0);
}
export fn validation_setup(scenario: u32) u32 { return @intFromBool(telemetry.setup(&state, scenario)); }
export fn validation_timing_setup(kind: u32, offset: f32, speed: f32, duration: f32, scale: f32) u32 {
    return @intFromBool(telemetry.timingSetup(&state, kind, offset, speed, duration, scale));
}
export fn validation_read(id: u32) f32 { return telemetry.read(&state, id); }
export fn get_steer() f32 { return state.steer; }
pub export fn get_score() u32 { return state.score; }
pub export fn is_finished() u32 { return @intFromBool(state.crashed); }

fn debugEdge(cam: camera.Camera, a: camera.Vec3, b: camera.Vec3) void {
    const p = cam.project(a) orelse return;
    const q = cam.project(b) orelse return;
    debug_line(p.x, p.y, q.x, q.y);
}
fn debugFootprint(cam: camera.Camera, x: f32, z: f32, radius: f32, depth: f32) void {
    const a: camera.Vec3 = .{ .x = x-radius, .y = 0, .z = z-depth };
    const b: camera.Vec3 = .{ .x = x+radius, .y = 0, .z = z-depth };
    const c: camera.Vec3 = .{ .x = x+radius, .y = 0, .z = z+depth };
    const d: camera.Vec3 = .{ .x = x-radius, .y = 0, .z = z+depth };
    debugEdge(cam,a,b);
    if (depth > 0) {
        debugEdge(cam,b,c);
        debugEdge(cam,c,d);
        debugEdge(cam,d,a);
    }
}
fn drawDebug(cam: camera.Camera) void {
    if (!state.debug_draw) return;
    for (state.activeObjects()) |o| {
        if (!o.enabled or o.z < -2 or o.z > game.max_depth) continue;
        const radius = collision.radius(o.kind);
        // Trees have a swept rectangular trunk footprint. Low obstacles
        // and ramps use a zero-depth center/lip crossing, not sprite AABBs.
        const depth: f32 = if (o.kind == .tree or o.kind == .small_tree) collision.depthRadius(o.kind) else 0;
        debugFootprint(cam,o.x,o.z,radius,depth);
        if (o.kind == .ramp) {
            const a: camera.Vec3 = .{ .x = o.x-radius, .y = 0, .z = o.z-ramp.length };
            const b: camera.Vec3 = .{ .x = o.x+radius, .y = 0, .z = o.z-ramp.length };
            const c: camera.Vec3 = .{ .x = o.x+radius, .y = ramp.height, .z = o.z };
            const d: camera.Vec3 = .{ .x = o.x-radius, .y = ramp.height, .z = o.z };
            debugEdge(cam,a,b); debugEdge(cam,b,c); debugEdge(cam,c,d); debugEdge(cam,d,a);
        }
        if (collision.isLow(o.kind)) {
            const h = collision.obstacleHeight(o.kind,state.settings.boulder_scale,state.settings.stump_scale);
            debugEdge(cam,.{.x=o.x-radius,.y=0,.z=o.z},.{.x=o.x-radius,.y=h,.z=o.z});
            debugEdge(cam,.{.x=o.x+radius,.y=0,.z=o.z},.{.x=o.x+radius,.y=h,.z=o.z});
            debugEdge(cam,.{.x=o.x-radius,.y=h,.z=o.z},.{.x=o.x+radius,.y=h,.z=o.z});
        }
    }
    // A point is the actual player collision model. The square marks it;
    // its eight-pixel size is only a visual aid, not an added collision radius.
    const p = cam.project(.{ .x = state.x, .y = 0, .z = 0 }) orelse return;
    debug_line(p.x-4,p.y-4,p.x+4,p.y-4);
    debug_line(p.x+4,p.y-4,p.x+4,p.y+4);
    debug_line(p.x+4,p.y+4,p.x-4,p.y+4);
    debug_line(p.x-4,p.y+4,p.x-4,p.y-4);
}

pub export fn preview(dt: f32) void {
    state.coast(std.math.clamp(dt, 0, 0.05));
    paint(true);
}

pub export fn render() void {
    paint(false);
}

fn paint(title: bool) void {
    rl.BeginDrawing();
    defer rl.EndDrawing();
    rl.ClearBackground(.{.r=245,.g=245,.b=245,.a=255});
    const cam = camera.Camera.following(state.camera_x);
    const floor = cam.project(.{ .x = state.x, .y = 0, .z = 0 }) orelse return;
    debug_begin(@intFromBool(state.debug_draw));
    world_begin(state.bank, floor.x, floor.y);
    rect(-1000, -1000, 2800, 2600, 0xa7e6ed);
    drawTerrain(state.camera_x, cam.horizon() - 272);

    // Selection ordering avoids allocations: draw the farthest remaining object.
    var drawn: [game.max_objects]bool = @splat(false);
    const objects = state.activeObjects();
    var rider_drawn = title or state.crashed;
    for (0..objects.len) |_| {
        var best: ?usize = null;
        for (objects, 0..) |o, i| {
            if (drawn[i]) continue;
            if (best == null or o.z > objects[best.?].z) best = i;
        }
        const i = best orelse break;
        drawn[i] = true;
        const o = objects[i];
        if (!title and !state.crashed and o.z < 0 and state.air > 0 and (o.kind == .ice or o.kind == .stump)) continue;
        if (o.z < 0 and !rider_drawn) {
            drawNearLowObstacles(cam);
            drawRider(cam);
            rider_drawn = true;
        }
        drawObject(cam, o);
    }
    if (!rider_drawn) {
        drawNearLowObstacles(cam);
        drawRider(cam);
    }
    debug_end();
    if (!title and !state.crashed) drawDebug(cam);
    if (!title and state.crashed and state.crash_time < 0.4) {
        rider_sprite(9, floor.x, floor.y + 265 * state.crash_time / 0.4, 295, 265, 0);
    }
    world_end();
    rect(0, game.play_bottom, game.width, game.height - game.play_bottom, 0x0564ac);
    if (title) {
        rect(0,0,800,58,0x1552a0);
        presentation.prompt();
        return;
    }
    hud(state.score, state.progress.number, state.progress.target(), state.paused, state.progress.banner_time > 0 and !state.crashed);
    if (state.crashed and state.crash_time >= 1.8) presentation.prompt();
    if (state.debug_draw and !state.crashed and !state.paused) {
        const green: rl.Color = .{.r=0,.g=130,.b=35,.a=255};
        const hint: [*:0]const u8 = if (state.air > 0) "AIRBORNE" else if (state.armed_index != null) "ARMED - awaiting contact" else if (state.launchCandidate() != null) "SPACE WINDOW OPEN" else "WAIT - approach boulder or ramp";
        rl.DrawText(hint, 8, 64, 18, green);
    }
    if (state.message_time > 0 or (state.crashed and state.last_points > 0 and state.crash_time < 1.8)) {
        trick_text(state.last_result, state.last_multiplier, state.last_points, state.score, !state.crashed and !state.paused);
    }
}

// Silhouette points hand-traced in logical coordinates from the clearer
// recording at 1:39.1. Overscan prevents exposed edges during banking.
const Vertex = struct { x: f32, y: f32 };
fn silhouette(points: []const Vertex, shift: f32, y_shift: f32, rgb: u32) void {
    path_begin(points[0].x + shift, points[0].y + y_shift);
    for (points[1..]) |p| path_point(p.x + shift, p.y + y_shift);
    path_point(points[points.len - 1].x + shift, 1500);
    path_point(points[0].x + shift, 1500);
    path_fill(rgb);
}

fn drawTerrain(camera_x: f32, y_shift: f32) void {
    const mountains = [_]Vertex{
        .{ .x = -1000, .y = 280 }, .{ .x = -240, .y = 280 }, .{ .x = 78, .y = 239 },
        .{ .x = 104, .y = 218 }, .{ .x = 143, .y = 168 },
        .{ .x = 191, .y = 132 }, .{ .x = 223, .y = 149 },
        .{ .x = 245, .y = 179 }, .{ .x = 262, .y = 179 },
        .{ .x = 295, .y = 201 }, .{ .x = 330, .y = 232 },
        .{ .x = 360, .y = 256 }, .{ .x = 378, .y = 242 },
        .{ .x = 397, .y = 242 }, .{ .x = 413, .y = 275 },
        .{ .x = 439, .y = 255 }, .{ .x = 480, .y = 212 },
        .{ .x = 513, .y = 229 }, .{ .x = 524, .y = 277 },
        .{ .x = 618, .y = 259 }, .{ .x = 680, .y = 213 },
        .{ .x = 710, .y = 211 }, .{ .x = 762, .y = 185 },
        .{ .x = 1040, .y = 238 }, .{ .x = 1800, .y = 238 },
    };
    const valley = [_]Vertex{
        .{ .x = -1000, .y = 85 }, .{ .x = -240, .y = 85 }, .{ .x = -40, .y = 150 },
        .{ .x = 0, .y = 166 }, .{ .x = 40, .y = 184 },
        .{ .x = 88, .y = 216 }, .{ .x = 132, .y = 240 },
        .{ .x = 187, .y = 253 }, .{ .x = 250, .y = 266 },
        .{ .x = 315, .y = 272 }, .{ .x = 400, .y = 272 },
        .{ .x = 494, .y = 272 }, .{ .x = 553, .y = 264 },
        .{ .x = 616, .y = 248 }, .{ .x = 672, .y = 226 },
        .{ .x = 723, .y = 200 }, .{ .x = 771, .y = 172 },
        .{ .x = 800, .y = 163 }, .{ .x = 1040, .y = 85 }, .{ .x = 1800, .y = 85 },
    };
    silhouette(&mountains, -camera_x * 40, y_shift, 0x80bfc6);
    silhouette(&valley, -camera_x * 70, y_shift, 0xeef7fe);
}
