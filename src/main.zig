const game = @import("game.zig");
const config = @import("config.zig");
const camera = @import("camera.zig");
const ramp = @import("render/ramp.zig");
const level = @import("level.zig");
const collision = @import("collision.zig");

// The browser provides these primitives. Zig controls all drawing decisions.
extern "env" fn rect(x: f32, y: f32, w: f32, h: f32, rgb: u32) void;
extern "env" fn world_begin(bank: f32, horizon_y: f32) void;
extern "env" fn world_end() void;
extern "env" fn path_begin(x: f32, y: f32) void;
extern "env" fn path_point(x: f32, y: f32) void;
extern "env" fn path_fill(rgb: u32) void;
extern "env" fn sprite(id: u32, x: f32, y: f32, w: f32, h: f32) void;
extern "env" fn hud(score: u32, level_number: u32, target: u32, crashed: u32, paused: u32, gate: u32, completed: u32, banner: u32) void;
extern "env" fn gate_sign(x: f32, y: f32, w: f32) void;
extern "env" fn trick_text(spins: u32, flips: u32, grabs: u32, multiplier: u32, points: u32, ramp: u32) void;
extern "env" fn rider_sprite(id: u32, x: f32, y: f32, w: f32, h: f32, lean: f32) void;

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
    const riding: Sprite = if (state.steer < -0.22) .ride_left else if (state.steer > 0.92) .ride_hard_right else if (state.steer > 0.22) .ride_right else .ride_center;
    const trick_pose = if (state.air > 0) state.sequence.pose() else null;
    const id = trick_pose orelse @intFromEnum(riding);
    // Keep standing poses at a consistent height; crouched and inverted
    // poses preserve their relative source dimensions instead of stretching.
    const relative_height: f32 = if (trick_pose != null) switch (id) {
        4, 5, 6, 7 => 0.61, 8 => 0.75, 9 => 1.02, 10 => 1.18, 11 => 0.78, else => 1,
    } else 1;
    const lean: f32 = if (state.crashed) state.crash_time * 3.2 else if (trick_pose != null) 0 else state.steer * 0.06;
    rider_sprite(id, board.x, board.y, 0, (board.y - head.y) * relative_height, lean);
}

export fn init() void {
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
export fn update(dt: f32, keys: u32) void {
    state.update(dt, keys);
}

export fn take_events() u32 {
    const events = state.events;
    state.events = 0;
    return events;
}

export fn toggle_debug() u32 {
    state.debug_draw = !state.debug_draw;
    return @intFromBool(state.debug_draw);
}
export fn is_riding() u32 {
    return @intFromBool(!state.crashed and !state.paused and !state.progress.completed and state.air <= 0);
}
export fn get_steer() f32 { return state.steer; }
export fn get_score() u32 { return state.score; }
export fn is_finished() u32 { return @intFromBool(state.crashed or state.progress.completed); }

fn drawGate(cam: camera.Camera) void {
    if (!state.progress.gate_active) return;
    const z = state.progress.gate_z;
    const left = cam.project(.{ .x = -level.gate_half_width, .y = 0, .z = z }) orelse return;
    const right = cam.project(.{ .x = level.gate_half_width, .y = 0, .z = z }) orelse return;
    const lt = cam.project(.{ .x = -level.gate_half_width, .y = 1.5, .z = z }) orelse return;
    const rt = cam.project(.{ .x = level.gate_half_width, .y = 1.5, .z = z }) orelse return;
    const pole = @max(2, left.pixels_per_unit * 0.045);
    rect(left.x - pole / 2, lt.y, pole, left.y - lt.y, 0x1552a0);
    rect(right.x - pole / 2, rt.y, pole, right.y - rt.y, 0x1552a0);
    gate_sign((lt.x + rt.x) / 2, lt.y, rt.x - lt.x);
}

fn drawDebug(cam: camera.Camera) void {
    if (!state.debug_draw) return;
    for (state.activeObjects()) |o| {
        if (!o.enabled or o.z < -2 or o.z > game.max_depth) continue;
        const radius = if (o.kind == .ramp) ramp.half_width else collision.radius(o.kind);
        const a = cam.project(.{ .x = o.x - radius, .y = 0, .z = o.z }) orelse continue;
        const b = cam.project(.{ .x = o.x + radius, .y = 0, .z = o.z }) orelse continue;
        rect(a.x, a.y - 2, b.x - a.x, 4, 0xe5211a);
        if (o.kind == .tree or o.kind == .small_tree) {
            const front = cam.project(.{ .x = o.x, .y = 0, .z = o.z - collision.depthRadius(o.kind) }) orelse continue;
            const back = cam.project(.{ .x = o.x, .y = 0, .z = o.z + collision.depthRadius(o.kind) }) orelse continue;
            rect(a.x, back.y, 2, front.y - back.y, 0xe5211a);
            rect(b.x, back.y, 2, front.y - back.y, 0xe5211a);
        }
        if (collision.isLow(o.kind)) {
            const top = cam.project(.{ .x = o.x, .y = collision.obstacleHeight(o.kind, state.settings.boulder_scale, state.settings.stump_scale), .z = o.z }) orelse continue;
            rect(top.x - 2, top.y, 4, a.y - top.y, 0x1552a0);
        }
    }
}

export fn render() void {
    const cam: camera.Camera = .{ .x = state.camera_x };
    world_begin(state.bank, cam.horizon());
    rect(-1000, -1000, 2800, 2600, 0xa7e6ed);
    drawTerrain(state.camera_x, cam.horizon() - 272);

    // Selection ordering avoids allocations: draw the farthest remaining object.
    var drawn: [game.max_objects]bool = @splat(false);
    const objects = state.activeObjects();
    var rider_drawn = false;
    var gate_drawn = false;
    for (0..objects.len) |_| {
        var best: ?usize = null;
        for (objects, 0..) |o, i| {
            if (drawn[i]) continue;
            if (best == null or o.z > objects[best.?].z) best = i;
        }
        const i = best orelse break;
        drawn[i] = true;
        const o = objects[i];
        if (!gate_drawn and state.progress.gate_active and o.z < state.progress.gate_z) {
            drawGate(cam);
            gate_drawn = true;
        }
        if (o.z < 0 and state.air > 0 and (o.kind == .ice or o.kind == .stump)) continue;
        if (o.z < 0 and !rider_drawn) {
            drawNearLowObstacles(cam);
            drawRider(cam);
            rider_drawn = true;
        }
        drawObject(cam, o);
    }
    if (!gate_drawn) drawGate(cam);
    if (!rider_drawn) {
        drawNearLowObstacles(cam);
        drawRider(cam);
    }
    drawDebug(cam);
    world_end();
    rect(0, game.play_bottom, game.width, game.height - game.play_bottom, 0x0564ac);
    hud(state.score, state.progress.number, state.progress.target(), @intFromBool(state.crashed), @intFromBool(state.paused), @intFromBool(state.progress.gate_active), @intFromBool(state.progress.completed), @intFromBool(state.progress.banner_time > 0));
    if (state.message_time > 0 and !state.crashed and !state.paused and !state.progress.completed) {
        const result = state.last_result;
        trick_text(result.spins, result.flips, result.grabs, result.multiplier(), state.last_points, @intFromBool(result.ramp));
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
