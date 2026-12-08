const game = @import("game.zig");

// The browser provides these primitives. Zig controls all drawing decisions.
extern "env" fn rect(x: f32, y: f32, w: f32, h: f32, rgb: u32) void;
extern "env" fn world_begin(bank: f32) void;
extern "env" fn world_end() void;
extern "env" fn path_begin(x: f32, y: f32) void;
extern "env" fn path_point(x: f32, y: f32) void;
extern "env" fn path_fill(rgb: u32) void;
extern "env" fn sprite(id: u32, x: f32, y: f32, scale: f32) void;
extern "env" fn hud(score: u32, level: u32, crashed: u32, paused: u32) void;
extern "env" fn trick_text(spins: u32, flips: u32, grabs: u32, multiplier: u32, points: u32, ramp: u32) void;
extern "env" fn rider_sprite(id: u32, x: f32, y: f32, scale: f32, lean: f32, airborne: u32) void;

var state: game.Game = .{};

const Sprite = enum(u32) {
    ride_right = 0, ride_center = 1, ride_left = 2,
    ride_hard_right = 3, grab_back = 4, grab_front = 5,
    grab_side_left = 6, grab_side_right = 7,
    flip_overhead = 8, flip_inverted = 9, flip_diagonal = 10, flip_board_base = 11,
    tree_large = 12, tree_small = 13, ice_mound = 14, stump = 15, ramp = 16, shadow = 17,
};

fn draw(id: Sprite, x: f32, y: f32, scale: f32) void {
    sprite(@intFromEnum(id), x, y, scale);
}

export fn init() void {
    state = .{};
}

export fn update(dt: f32, keys: u32) void {
    state.update(dt, keys);
}

export fn render() void {
    world_begin(state.bank);
    rect(-240, -240, 1280, 1030, 0xa7e6ed);
    drawTerrain(state.camera_x);

    // Selection ordering avoids allocations: draw the farthest remaining object.
    var drawn: [game.object_count]bool = @splat(false);
    for (0..state.objects.len) |_| {
        var best: ?usize = null;
        for (state.objects, 0..) |o, i| {
            if (drawn[i]) continue;
            if (best == null or o.z > state.objects[best.?].z) best = i;
        }
        const i = best orelse break;
        drawn[i] = true;
        const o = state.objects[i];
        if (o.z < -2 or o.z > game.max_depth) continue;
        const p = game.project(o.x, o.z, state.camera_x);
        switch (o.kind) {
            .tree => draw(.tree_large, p.x, p.y, p.scale * 1.35),
            .small_tree => draw(.tree_small, p.x, p.y, p.scale * 0.82),
            .ice => draw(.ice_mound, p.x, p.y, p.scale * 0.36),
            .stump => draw(.stump, p.x, p.y, p.scale * 0.72),
            .ramp => draw(.ramp, p.x, p.y, p.scale * 1.3),
        }
    }

    const player = game.project(state.x, 0, state.camera_x);
    const jump_height = state.jumpHeight();
    draw(.shadow, player.x, player.y - 8, 0.5 - jump_height * 0.0015);
    const y = player.y - jump_height;
    const riding: Sprite = if (state.steer < -0.22) .ride_left else if (state.steer > 0.72) .ride_hard_right else if (state.steer > 0.22) .ride_right else .ride_center;
    const trick_pose = if (state.air > 0) state.sequence.pose() else null;
    const id = trick_pose orelse @intFromEnum(riding);
    rider_sprite(id, player.x, y, if (trick_pose != null) 0.62 else 0.55, if (trick_pose != null) 0 else state.steer * 0.10, @intFromBool(state.air > 0));
    world_end();
    rect(0, 500, game.width, 50, 0x0564ac);
    const level: u32 = if (state.score < 30000) 1 else if (state.score < 70000) 2 else if (state.score < 120000) 3 else if (state.score < 170000) 4 else if (state.score < 220000) 5 else 6;
    hud(state.score, level, @intFromBool(state.crashed), @intFromBool(state.paused));
    if (state.message_time > 0 and !state.crashed and !state.paused) {
        const result = state.last_result;
        trick_text(result.spins, result.flips, result.grabs, result.multiplier(), state.last_points, @intFromBool(result.ramp));
    }
}

// Silhouette points hand-traced in logical coordinates from the clearer
// recording at 1:39.1. Overscan prevents exposed edges during banking.
const Vertex = struct { x: f32, y: f32 };
fn silhouette(points: []const Vertex, shift: f32, rgb: u32) void {
    path_begin(points[0].x + shift, points[0].y);
    for (points[1..]) |p| path_point(p.x + shift, p.y);
    path_point(points[points.len - 1].x + shift, 850);
    path_point(points[0].x + shift, 850);
    path_fill(rgb);
}

fn drawTerrain(camera_x: f32) void {
    const mountains = [_]Vertex{
        .{ .x = -240, .y = 280 }, .{ .x = 78, .y = 239 },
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
        .{ .x = 1040, .y = 238 },
    };
    const valley = [_]Vertex{
        .{ .x = -240, .y = 85 }, .{ .x = -40, .y = 150 },
        .{ .x = 0, .y = 166 }, .{ .x = 40, .y = 184 },
        .{ .x = 88, .y = 216 }, .{ .x = 132, .y = 240 },
        .{ .x = 187, .y = 253 }, .{ .x = 250, .y = 266 },
        .{ .x = 315, .y = 272 }, .{ .x = 400, .y = 272 },
        .{ .x = 494, .y = 272 }, .{ .x = 553, .y = 264 },
        .{ .x = 616, .y = 248 }, .{ .x = 672, .y = 226 },
        .{ .x = 723, .y = 200 }, .{ .x = 771, .y = 172 },
        .{ .x = 800, .y = 163 }, .{ .x = 1040, .y = 85 },
    };
    silhouette(&mountains, -camera_x * 22, 0x80bfc6);
    silhouette(&valley, -camera_x * 38, 0xeef7fe);
}
