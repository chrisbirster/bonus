const std = @import("std");

pub const width: f32 = 800;
pub const height: f32 = 550;
pub const horizon: f32 = 245;
pub const ground: f32 = 490;
pub const max_depth: f32 = 30;
pub const left: u32 = 1;
pub const right: u32 = 2;
pub const restart: u32 = 4;
pub const jump: u32 = 8;
pub const pause: u32 = 16;
pub const downhill_speed: f32 = 18;
pub const ramp_air: f32 = 0.85;
pub const jump_air: f32 = 0.55;

pub const Kind = enum { tree, ice, stump, ramp };
pub const Object = struct { kind: Kind, x: f32, z: f32 };
pub const Point = struct { x: f32, y: f32, scale: f32 };

pub fn project(x: f32, z: f32, player_x: f32) Point {
    const scale = 1.0 / (1.0 + @max(z, 0) * 0.24);
    return .{
        .x = width * 0.5 + (x - player_x * 0.30) * 310 * scale,
        .y = horizon + (ground - horizon) * scale,
        .scale = scale,
    };
}

pub const Game = struct {
    x: f32 = 0,
    steer: f32 = 0,
    air: f32 = 0,
    airtime: f32 = jump_air,
    ramp_trick: bool = false,
    paused: bool = false,
    score: u32 = 0,
    distance: f32 = 0,
    crashed: bool = false,
    objects: [8]Object = .{
        .{ .kind = .tree, .x = -0.8, .z = 12 },
        .{ .kind = .ice, .x = 0.7, .z = 17 },
        .{ .kind = .ramp, .x = 0, .z = 23 },
        .{ .kind = .stump, .x = -0.35, .z = 27 },
        .{ .kind = .tree, .x = 0.85, .z = 31 },
        .{ .kind = .ice, .x = -0.65, .z = 36 },
        .{ .kind = .ramp, .x = 0.30, .z = 41 },
        .{ .kind = .tree, .x = 0.45, .z = 46 },
    },

    pub fn update(self: *Game, dt_raw: f32, keys: u32) void {
        if (keys & restart != 0) {
            self.* = .{};
            return;
        }
        if (keys & pause != 0 and !self.crashed) self.paused = !self.paused;
        if (self.crashed or self.paused) return;
        if (keys & jump != 0 and self.air == 0) {
            self.air = jump_air;
            self.airtime = jump_air;
            self.ramp_trick = false;
        }
        const dt = std.math.clamp(dt_raw, 0, 0.05);
        const target: f32 = if (keys & left != 0 and keys & right == 0) -1 else if (keys & right != 0 and keys & left == 0) 1 else 0;
        self.steer += (target - self.steer) * @min(dt * 10, 1);
        self.x = std.math.clamp(self.x + self.steer * dt * 1.45, -1, 1);
        if (self.air > 0) {
            self.air = @max(0, self.air - dt);
            if (self.air == 0 and self.ramp_trick) self.score += 1500;
        }
        const speed: f32 = downhill_speed;
        self.distance += speed * dt;
        for (&self.objects) |*object| {
            const previous = object.z;
            object.z -= speed * dt;
            if (previous > 0 and object.z <= 0 and @abs(object.x - self.x) < 0.19 and self.air == 0) {
                if (object.kind == .ramp) {
                    self.air = ramp_air;
                    self.airtime = ramp_air;
                    self.ramp_trick = true;
                } else {
                    self.crashed = true;
                }
            }
            if (object.z < -1) object.z += 40;
        }
    }

    pub fn jumpHeight(self: Game) f32 {
        if (self.air <= 0) return 0;
        const progress = 1 - self.air / self.airtime;
        return 4 * progress * (1 - progress) * (if (self.ramp_trick) @as(f32, 120) else @as(f32, 70));
    }
};

test "near objects project lower and larger" {
    const near = project(0, 0, 0);
    const far = project(0, 25, 0);
    try std.testing.expect(near.y > far.y and near.scale > far.scale);
}

test "ramp launches and landing awards points" {
    var g: Game = .{};
    g.objects[2].z = 0.1;
    g.update(0.05, 0);
    try std.testing.expect(g.air > 0);
    for (0..20) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 1500), g.score);
}

test "obstacle collision and reset" {
    var g: Game = .{};
    g.objects[0].x = 0;
    g.objects[0].z = 0.1;
    g.update(0.05, 0);
    try std.testing.expect(g.crashed);
    g.update(0, restart);
    try std.testing.expect(!g.crashed);
}

test "steering stays on slope" {
    var g: Game = .{};
    for (0..100) |_| {
        g.update(0.05, right);
        g.crashed = false;
    }
    try std.testing.expect(g.x <= 1 and g.x > 0);
}

test "space jumps and pause freezes simulation" {
    var g: Game = .{};
    g.update(0.02, jump);
    try std.testing.expect(g.air > 0 and !g.ramp_trick);
    const air = g.air;
    const distance = g.distance;
    g.update(0.05, pause);
    try std.testing.expect(g.paused);
    g.update(0.05, right);
    try std.testing.expectEqual(air, g.air);
    try std.testing.expectEqual(distance, g.distance);
    g.update(0.05, pause);
    try std.testing.expect(!g.paused and g.distance > distance);
}
test "speed is increased and a jump cannot restart midair" {
    var g: Game = .{};
    g.update(0.05, jump);
    const air = g.air;
    g.update(0.05, jump);
    try std.testing.expect(g.air < air);
    try std.testing.expectApproxEqAbs(@as(f32, 1.8), g.distance, 0.0001);
}
