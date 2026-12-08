const game = @import("game.zig");

// The browser provides these primitives. Zig controls all drawing decisions.
extern "env" fn rect(x: f32, y: f32, w: f32, h: f32, rgb: u32) void;
extern "env" fn triangle(ax: f32, ay: f32, bx: f32, by: f32, cx: f32, cy: f32, rgb: u32) void;
extern "env" fn sprite(id: u32, x: f32, y: f32, scale: f32) void;
extern "env" fn hud(score: u32, level: u32, crashed: u32, paused: u32) void;

var state: game.Game = .{};

const Sprite = enum(u32) {
    ride_right = 0, ride_center = 1, ride_left = 2,
    ride_hard_right = 3, grab_back = 4, grab_front = 5,
    grab_side_left = 6, grab_side_right = 7,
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
    rect(0, 0, game.width, game.height, 0xb4eeee);
    triangle(15, 245, 195, 72, 405, 245, 0x92cacc);
    triangle(240, 245, 335, 190, 410, 245, 0x92cacc);
    triangle(365, 245, 475, 156, 565, 245, 0x92cacc);
    triangle(570, 245, 720, 135, 800, 245, 0x92cacc);
    rect(0, game.horizon, game.width, game.ground - game.horizon + 10, 0xf0f8fc);
    triangle(0, 100, 0, 245, 420, 245, 0xf0f8fc);
    triangle(800, 145, 800, 245, 465, 245, 0xf0f8fc);

    // Selection ordering avoids allocations: draw the farthest remaining object.
    var drawn: [8]bool = @splat(false);
    for (0..state.objects.len) |_| {
        var best: ?usize = null;
        for (state.objects, 0..) |o, i| {
            if (drawn[i]) continue;
            if (best == null or o.z > state.objects[best.?].z) best = i;
        }
        const i = best orelse break;
        drawn[i] = true;
        const o = state.objects[i];
        if (o.z < 0 or o.z > game.max_depth) continue;
        const p = game.project(o.x, o.z, state.x);
        switch (o.kind) {
            .tree => draw(.tree_large, p.x, p.y, p.scale * 1.5),
            .ice => draw(.ice_mound, p.x, p.y, p.scale * 0.45),
            .stump => draw(.stump, p.x, p.y, p.scale * 0.85),
            .ramp => draw(.ramp, p.x, p.y, p.scale * 1.1),
        }
    }

    const player = game.project(state.x, 0, state.x);
    draw(.shadow, player.x, player.y - 8, 0.5);
    const y = player.y - state.jumpHeight();
    if (state.air > 0 and state.ramp_trick) {
        const progress = 1 - state.air / state.airtime;
        const id: Sprite = if (progress < 0.18) .grab_back else if (progress < 0.38) .grab_side_right else if (progress < 0.62) .grab_front else if (progress < 0.82) .grab_side_left else .grab_back;
        draw(id, player.x, y, 0.62);
    } else {
        const id: Sprite = if (state.steer < -0.2) .ride_left else if (state.steer > 0.2) .ride_right else .ride_center;
        draw(id, player.x, y, 0.55);
    }
    rect(0, 500, game.width, 50, 0x0564ac);
    const level: u32 = if (state.score < 30000) 1 else if (state.score < 70000) 2 else if (state.score < 120000) 3 else if (state.score < 170000) 4 else if (state.score < 220000) 5 else 6;
    hud(state.score, level, @intFromBool(state.crashed), @intFromBool(state.paused));
}
