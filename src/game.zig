const std = @import("std");
const tricks = @import("tricks.zig");
const camera = @import("camera.zig");
const ramp = @import("render/ramp.zig");

pub const width: f32 = 800;
pub const height: f32 = 550;
pub const horizon: f32 = 272;
pub const ground: f32 = 480;
pub const max_depth: f32 = 70;
pub const row_count = 12;
pub const row_spacing: f32 = 6;
pub const course_length: f32 = row_spacing * row_count;
pub const object_count = row_count * 2;
pub const bank_limit: f32 = 0.15;
pub const left: u32 = 1;
pub const right: u32 = 2;
pub const restart: u32 = 4;
pub const jump: u32 = 8;
pub const pause: u32 = 16;
pub const downhill_speed: f32 = 18;
pub const ramp_air: f32 = 0.85;
pub const jump_air: f32 = 0.55;

pub const Kind = enum { tree, small_tree, ice, stump, ramp };
pub const Object = struct { kind: Kind, x: f32, z: f32 };
// Two obstacles per row with at least one open route. The repeating pattern
// changes on every recycled row without random allocations or host calls.
fn rowPair(serial: u32, z: f32) [2]Object {
    const Pattern = struct { a: Kind, ax: f32, b: Kind, bx: f32 };
    const patterns = [_]Pattern{
        .{ .a = .tree, .ax = -0.85, .b = .small_tree, .bx = 1.25 },
        .{ .a = .ice, .ax = 0.78, .b = .stump, .bx = -1.15 },
        .{ .a = .ramp, .ax = 0, .b = .tree, .bx = -1.35 },
        .{ .a = .small_tree, .ax = -0.65, .b = .stump, .bx = 0.95 },
        .{ .a = .ice, .ax = -0.65, .b = .tree, .bx = 1.4 },
        .{ .a = .stump, .ax = 0.35, .b = .small_tree, .bx = -1.2 },
        .{ .a = .ramp, .ax = 0.55, .b = .tree, .bx = -1.05 },
        .{ .a = .tree, .ax = 0.62, .b = .ice, .bx = -1.3 },
        .{ .a = .stump, .ax = -0.35, .b = .small_tree, .bx = 1.15 },
        .{ .a = .ramp, .ax = -0.55, .b = .tree, .bx = 1.3 },
        .{ .a = .small_tree, .ax = 0.6, .b = .ice, .bx = -0.8 },
        .{ .a = .tree, .ax = -1.5, .b = .stump, .bx = 0.4 },
        .{ .a = .ice, .ax = 0.2, .b = .small_tree, .bx = 1.4 },
        .{ .a = .ramp, .ax = 0.1, .b = .tree, .bx = -1.3 },
        .{ .a = .stump, .ax = -0.6, .b = .ice, .bx = 0.8 },
        .{ .a = .small_tree, .ax = -1.4, .b = .tree, .bx = 0.75 },
    };
    const p = patterns[serial % patterns.len];
    return .{ .{ .kind = p.a, .x = p.ax, .z = z }, .{ .kind = p.b, .x = p.bx, .z = z } };
}

fn initialObjects() [object_count]Object {
    var objects: [object_count]Object = undefined;
    for (0..row_count) |i| {
        const pair = rowPair(@intCast(i), 8 + @as(f32, @floatFromInt(i)) * row_spacing);
        objects[i * 2] = pair[0];
        objects[i * 2 + 1] = pair[1];
    }
    return objects;
}

fn initialSerials() [row_count]u32 {
    var serials: [row_count]u32 = undefined;
    for (&serials, 0..) |*serial, i| serial.* = @intCast(i);
    return serials;
}

fn hitRadius(kind: Kind) f32 {
    return switch (kind) {
        .tree => 0.23, .small_tree => 0.16, .ice => 0.25,
        .stump => 0.13, .ramp => ramp.half_width,
    };
}

pub const Game = struct {
    x: f32 = 0,
    steer: f32 = 0,
    camera_x: f32 = 0,
    bank: f32 = 0,
    air: f32 = 0,
    airtime: f32 = jump_air,
    ramp_trick: bool = false,
    sequence: tricks.Sequence = .{},
    last_result: tricks.Result = .{},
    last_points: u32 = 0,
    message_time: f32 = 0,
    paused: bool = false,
    score: u32 = 0,
    distance: f32 = 0,
    crashed: bool = false,
    objects: [object_count]Object = initialObjects(),
    row_serials: [row_count]u32 = initialSerials(),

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
            self.sequence = tricks.Sequence.begin(false);
        }
        const dt = std.math.clamp(dt_raw, 0, 0.05);
        const target: f32 = if (keys & left != 0 and keys & right == 0) -1 else if (keys & right != 0 and keys & left == 0) 1 else 0;
        self.steer += (target - self.steer) * @min(dt * 10, 1);
        self.x = std.math.clamp(self.x + self.steer * dt * 1.45, -1, 1);
        self.camera_x += (self.x * 0.88 - self.camera_x) * @min(dt * 5, 1);
        self.bank += (self.steer * -bank_limit - self.bank) * @min(dt * 6, 1);
        self.message_time = @max(0, self.message_time - dt);
        var landing: ?tricks.Result = null;
        if (self.air > 0) {
            if (tricks.requested(keys)) |kind| self.sequence.request(kind, self.air);
            self.sequence.advance(@min(dt, self.air));
            self.air = @max(0, self.air - dt);
            if (self.air == 0) landing = self.sequence.result;
        }
        const speed: f32 = downhill_speed;
        self.distance += speed * dt;
        for (&self.objects) |*object| {
            const previous = object.z;
            object.z -= speed * dt;
            if (previous > 0 and object.z <= 0 and @abs(object.x - self.x) < hitRadius(object.kind) and self.air == 0) {
                if (object.kind == .ramp) {
                    self.air = ramp_air;
                    self.airtime = ramp_air;
                    self.ramp_trick = true;
                    self.sequence = tricks.Sequence.begin(true);
                } else {
                    self.crashed = true;
                }
            }
        }
        if (landing) |result| {
            if (!self.crashed and result.points() > 0) {
                self.last_result = result;
                self.last_points = result.points();
                self.score +|= self.last_points;
                self.message_time = 1.8;
            }
        }
        // Recycle complete rows together, keeping spacing stable.
        for (0..row_count) |i| {
            const index = i * 2;
            if (self.objects[index].z < -2) {
                const z = self.objects[index].z + course_length;
                self.row_serials[i] +%= row_count;
                const pair = rowPair(self.row_serials[i], z);
                self.objects[index] = pair[0];
                self.objects[index + 1] = pair[1];
            }
        }
    }

    pub fn riderElevation(self: Game) f32 {
        if (self.air > 0) {
            return self.jumpHeight() / 145 + if (self.ramp_trick) ramp.height * self.air / self.airtime else 0;
        }
        var lift: f32 = 0;
        for (self.objects) |o| if (o.kind == .ramp) {
            lift = @max(lift, ramp.lift(self.x, o.x, o.z));
        };
        return lift;
    }

    pub fn jumpHeight(self: Game) f32 {
        if (self.air <= 0) return 0;
        const progress = 1 - self.air / self.airtime;
        return 4 * progress * (1 - progress) * (if (self.ramp_trick) @as(f32, 120) else @as(f32, 70));
    }
};

test "near objects project lower and larger" {
    const cam: camera.Camera = .{};
    const near = cam.project(.{ .x = 0, .y = 0, .z = 0 }).?;
    const far = cam.project(.{ .x = 0, .y = 0, .z = 25 }).?;
    try std.testing.expect(near.y > far.y and near.pixels_per_unit > far.pixels_per_unit);
}

test "ramp launches and landing awards points" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 2;
    g.objects[0] = .{ .kind = .ramp, .x = 0, .z = 0.1 };
    g.update(0.05, 0);
    try std.testing.expect(g.air > 0);
    for (0..20) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 3500), g.score);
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

test "camera follows smoothly and banks within limit" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 3;
    for (0..12) |_| g.update(0.05, right);
    try std.testing.expect(g.camera_x > 0 and g.camera_x < g.x);
    try std.testing.expect(g.bank < 0 and @abs(g.bank) <= bank_limit);
    const bank = @abs(g.bank);
    for (0..8) |_| g.update(0.05, 0);
    try std.testing.expect(@abs(g.bank) < bank);
}

test "rider climbs ramp before takeoff" {
    var g: Game = .{};
    g.objects[0] = .{ .kind = .ramp, .x = 0, .z = ramp.length * 0.5 };
    try std.testing.expectApproxEqAbs(ramp.height * 0.5, g.riderElevation(), 0.0001);
    g.x = 0.5;
    try std.testing.expectEqual(@as(f32, 0), g.riderElevation());
}

test "row recycling preserves bounded object count and spacing" {
    var g: Game = .{};
    // Force just the first row across the recycle boundary.
    g.objects[0].z = -1.9;
    g.objects[1].z = -1.9;
    g.update(0.05, 0);
    try std.testing.expectEqual(@as(usize, 24), g.objects.len);
    try std.testing.expectEqual(@as(u32, row_count), g.row_serials[0]);
    try std.testing.expect(g.objects[0].z > 60);
    try std.testing.expectEqual(g.objects[0].z, g.objects[1].z);
}

test "manual jump can score a completed grab and only on landing" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 3;
    g.update(0.05, jump | tricks.grab_key);
    for (0..4) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 0), g.score);
    for (0..8) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 500), g.score);
    try std.testing.expect(g.message_time > 0);
}
test "crash on landing cancels trick points" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 3;
    g.air = 0.01;
    g.sequence = tricks.Sequence.begin(false);
    g.sequence.result.grabs = 1;
    g.sequence.result.actions = 1;
    g.objects[0] = .{ .kind = .tree, .x = 0, .z = 0.1 };
    g.update(0.05, 0);
    try std.testing.expect(g.crashed);
    try std.testing.expectEqual(@as(u32, 0), g.score);
}
