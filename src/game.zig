const std = @import("std");
const config = @import("config.zig");
const tricks = @import("tricks.zig");
const camera = @import("camera.zig");
const ramp = @import("render/ramp.zig");
const collision = @import("collision.zig");
const level = @import("level.zig");
const course = @import("course.zig");
const physics = @import("player/physics.zig");
const animation = @import("player/animation.zig");
const scoring = @import("scoring.zig");

pub const width: f32 = 800;
pub const height: f32 = 600;
pub const play_top: f32 = 58;
pub const play_bottom: f32 = 574;
pub const max_depth: f32 = 128;
pub const row_count = 8;
pub const row_spacing: f32 = 14;
pub const track_half_width: f32 = 2.2;
pub const steering_speed: f32 = 3.1;
pub const steering_response: f32 = 20;
pub const camera_follow: f32 = 0.96;
pub const camera_response: f32 = 16;
pub const camera_edge_limit: f32 = 0.68;
pub const camera_air_edge_limit: f32 = 0.60;
pub const scenery_spread: f32 = 2.4;
pub const low_hit_grace: f32 = 0.075;
pub const course_length: f32 = row_spacing * row_count;
pub const object_count = row_count * 2;
pub const max_rows = 20;
pub const max_objects = max_rows * 2;
pub const bank_limit: f32 = 0.30;
pub const left: u32 = 1;
pub const right: u32 = 2;
pub const restart: u32 = 4;
pub const jump: u32 = 8;
pub const pause: u32 = 16;
pub const downhill_speed: f32 = 18;
pub const ramp_air: f32 = 0.85;
pub const jump_air: f32 = 0.70;

pub const Kind = collision.Kind;
pub const Object = course.Object;
// Stagger two objects per course segment rather than presenting rigid pairs.
// Deterministic patterns keep ramps within reach and scenery on the flanks.
fn rowPair(serial: u32, z: f32, spacing: f32) [2]Object {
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
    const offset = [_]f32{ 2.1, 4.2, 1.4, 3.5, 2.8 };
    const ax = p.ax * (if (p.a == .ramp) @as(f32, 1.2) else scenery_spread);
    const bx = p.bx * scenery_spread;
    return .{
        .{ .kind = p.a, .x = ax, .z = z },
        .{ .kind = p.b, .x = bx, .z = z + offset[serial % offset.len] * spacing / row_spacing },
    };
}

fn initialObjectsFor(rows: usize) [max_objects]Object {
    var objects: [max_objects]Object = @splat(.{ .kind = .tree, .x = 0, .z = 0 });
    const spacing = course_length / @as(f32, @floatFromInt(rows));
    for (0..rows) |i| {
        const pair = rowPair(@intCast(i), 18 + @as(f32, @floatFromInt(i)) * spacing, spacing);
        objects[i * 2] = pair[0];
        objects[i * 2 + 1] = pair[1];
    }
    return objects;
}

fn initialObjects() [max_objects]Object {
    return initialObjectsFor(row_count);
}
fn initialSerials() [max_rows]u32 {
    var serials: [max_rows]u32 = undefined;
    for (&serials, 0..) |*serial, i| serial.* = @intCast(i);
    return serials;
}

fn hitRadius(kind: Kind) f32 {
    return switch (kind) {
        .ramp => ramp.half_width,
        else => collision.radius(kind),
    };
}

// Read-only diagnostic record of the last boulder/ramp center crossing.
// Status: 0 none, 1 cleared boulder, 2 boulder crash, 3 ramp launch,
// 4 ramp crossed while already airborne, 5 outside lateral hit area.
pub const Contact = struct {
    status: u32 = 0,
    distance: f32 = 0,
    delta_x: f32 = 0,
    remaining_air: f32 = 0,
};
// Provisional obstacle-relative Space window, in seconds rather than world units.
pub const trick_launch_window: f32 = 0.45;
pub const Game = struct {
    contact: Contact = .{},
    armed_index: ?usize = null,
    armed_keys: u32 = 0,
    settings: config.Settings = .{},
    progress: level.Progress = .{},
    debug_draw: bool = false,
    crash_time: f32 = 0,
    jump_buffer: f32 = 0,
    jump_buffer_keys: u32 = 0,
    events: u32 = 0,
    x: f32 = 0,
    steer: f32 = 0,
    camera_x: f32 = 0,
    bank: f32 = 0,
    air: f32 = 0,
    airtime: f32 = jump_air,
    ramp_trick: bool = false,
    spin_flight: bool = false,
    sequence: tricks.Sequence = .{},
    animation_state: animation.Controller = .{},
    last_result: tricks.Result = .{},
    last_points: u32 = 0,
    last_multiplier: u32 = 1,
    streak: scoring.Streak = .{},
    survival: scoring.Survival = .{},
    message_time: f32 = 0,
    paused: bool = false,
    score: u32 = 0,
    distance: f32 = 0,
    crashed: bool = false,
    pending_low_hit: f32 = 0,
    objects: [max_objects]Object = initialObjects(),
    row_serials: [max_rows]u32 = initialSerials(),

    pub fn update(self: *Game, dt_raw: f32, keys: u32) void {
        if (keys & restart != 0) {
            const settings = self.settings;
            const debug_draw = self.debug_draw;
            self.* = .{};
            self.debug_draw = debug_draw;
            self.applySettings(settings);
            return;
        }
        if (keys & pause != 0 and !self.crashed) self.paused = !self.paused;
        if (self.crashed) {
            const elapsed = std.math.clamp(dt_raw, 0, 0.05);
            self.crash_time = @min(2.0, self.crash_time + elapsed);
            self.coast(elapsed);
            return;
        }
        if (self.paused) return;
        const dt = std.math.clamp(dt_raw, 0, 0.05);
        if (keys & jump != 0 and self.air > 0) {
            self.jump_buffer = 0.10;
            self.jump_buffer_keys = keys;
        }
        self.jump_buffer = @max(0, self.jump_buffer - dt);
        self.animation_state.advance(dt);
        var started = false;
        if ((keys & jump != 0 or self.jump_buffer > 0) and self.air == 0) {
            const intent = if (keys & jump != 0) keys else self.jump_buffer_keys;
            self.jump_buffer = 0;
            self.jump_buffer_keys = 0;
            // Space only launches a trick if the rider is aligned with a
            // nearby blue boulder or ramp. Choose the nearest eligible object.
            if (self.launchCandidate()) |i| {
                // Capture the trick at the Space edge; leave the rider on the
                // slope until this exact object's center/lip reaches contact.
                self.armed_index = i;
                self.armed_keys = intent;
            } else if (self.pending_low_hit > 0) {
                // Keep the existing stump recovery, without a scored trick.
                self.beginFlight(intent, false, false);
                started = true;
            }
        }
        const target: f32 = if (keys & left != 0 and keys & right == 0) -1 else if (keys & right != 0 and keys & left == 0) 1 else 0;
        const previous_x = self.x;
        const response: f32 = if (target * self.steer < 0) 32 else steering_response;
        self.steer += (target - self.steer) * (1 - @exp(-dt * response));
        self.x = std.math.clamp(self.x + self.steer * dt * self.settings.steering_speed, -self.settings.field_width / 2, self.settings.field_width / 2);
        self.camera_x += (self.x * self.settings.camera_follow - self.camera_x) * (1 - @exp(-dt * camera_response));
        // Bound tracking lag to keep the rider within the visible playfield.
        self.camera_x = std.math.clamp(self.camera_x, self.x * self.settings.camera_follow - 0.18, self.x * self.settings.camera_follow + 0.18);
        self.constrainCamera();
        if (self.pending_low_hit > 0) {
            self.pending_low_hit = @max(0, self.pending_low_hit - dt);
            if (self.pending_low_hit == 0) {
                self.crashed = true;
                self.events |= 4;
                return;
            }
        }
        self.bank += (self.steer * -self.settings.bankRadians() - self.bank) * (1 - @exp(-dt * 9));
        self.streak.advance(dt);
        self.message_time = @max(0, self.message_time - dt);
        if (self.air > 0 and !started) {
            if (tricks.requested(keys)) |kind| self.requestTrick(kind);
        }
        const air_before = self.air;
        const airtime_before = self.airtime;
        const ramp_before = self.ramp_trick;
        var landing: ?tricks.Result = null;
        if (self.air > 0) {
            self.sequence.advance(@min(dt, self.air));
            self.air = @max(0, self.air - dt);
            if (self.air == 0) landing = self.sequence.result;
        }
        const speed: f32 = self.settings.downhill_speed;
        self.distance += speed * dt;
        for (self.objects[0..self.settings.rows() * 2], 0..) |*object, i| {
            const previous = object.z;
            object.z -= speed * dt;
            if (!object.enabled) continue;
            if (object.kind == .tree or object.kind == .small_tree) {
                if (collision.overlap(object.kind, previous_x - object.x, self.x - object.x, previous, object.z) != null) {
                    self.crashed = true;
                    self.events |= 4;
                }
                continue;
            }
            if (previous > 0 and object.z <= 0) {
                const contact_time = previous / speed;
                const fraction = std.math.clamp(contact_time / @max(dt, 0.000001), 0, 1);
                const contact_x = previous_x + (self.x - previous_x) * fraction;
                const remaining = @max(0, air_before - contact_time);
                const overlaps = @abs(object.x - contact_x) < hitRadius(object.kind);
                const armed = self.armed_index == i;
                const intent = self.armed_keys;
                if (armed) {
                    self.armed_index = null;
                    self.armed_keys = 0;
                }
                const airborne = remaining > 0 or self.air > 0;
                const launches = armed and overlaps and !airborne and (object.kind == .ice or object.kind == .ramp);
                if (object.kind == .ice or object.kind == .ramp) {
                    self.contact = .{
                        .status = if (!overlaps) 5 else if (object.kind == .ice) (if (airborne or launches) @as(u32, 1) else 2) else if (airborne) 4 else 3,
                        .distance = self.distance - speed * dt + previous,
                        .delta_x = contact_x - object.x,
                        .remaining_air = remaining,
                    };
                }
                if (!overlaps) continue;
                if (launches) {
                    self.beginFlight(intent, object.kind == .ramp, true);
                    self.contact.remaining_air = self.air;
                    self.advanceLaunch(dt - contact_time);
                    continue;
                }
                if (object.kind == .ramp) {
                    if (airborne) continue;
                    self.beginFlight(keys, true, tricks.requested(keys) != null);
                    self.contact.remaining_air = self.air;
                    self.advanceLaunch(dt - contact_time);
                } else if (collision.isLow(object.kind)) {
                    // Boulders use the original arcade rule: a jump that is
                    // active at contact clears the rock. The rendered parabola
                    // must not create a second, invisible timing requirement.
                    // Grounded contact is still an immediate wipeout.
                    if (object.kind == .ice and airborne) continue;
                    if (object.kind == .stump) {
                        const h = collision.obstacleHeight(object.kind, self.settings.boulder_scale, self.settings.stump_scale);
                        if (collision.clearsLow(h, remaining, airtime_before, ramp_before, ramp.height)) continue;
                    }
                    if (object.kind == .stump and remaining == 0) {
                        if (self.pending_low_hit == 0) self.pending_low_hit = low_hit_grace;
                    } else {
                        self.crashed = true;
                        self.events |= 4;
                    }
                } else {
                    // A manual or ramp jump cannot clear a tree trunk.
                    self.crashed = true;
                    self.events |= 4;
                }
            }
        }
        if (landing) |result| {
            if (!self.crashed and self.pending_low_hit == 0) {
                self.events |= 2;
                if (self.air == 0) self.animation_state.land(result.points() > 0);
            }
            if (!self.crashed and self.pending_low_hit == 0) {
                const award = self.streak.award(result);
                if (award.points > 0) {
                    self.last_result = result;
                    self.last_points = award.points;
                    self.last_multiplier = award.multiplier;
                    self.score +|= award.points;
                    self.events |= 8;
                    self.message_time = 1.8;
                }
            }
        }
        if (!self.crashed and self.pending_low_hit == 0) {
            self.score +|= self.survival.advance(self.progress.number, dt);
            if (self.progress.advance(self.score, dt)) {
                self.events |= 16;
                // The next landing after a scoring level exit shows 2x
                // (39–42s and 88–90s), even after a 6x award.
                self.streak.count = @min(1, self.streak.count);
                // Rebuild only the distant course at a transition; near
                // obstacles remain where the player already saw them.
                const spacing = course_length / @as(f32, @floatFromInt(self.settings.rows()));
                for (0..self.settings.rows()) |i| {
                    const index = i * 2;
                    if (self.objects[index].z < 24) continue;
                    const base = rowPair(self.row_serials[i], self.objects[index].z, spacing);
                    const pair = course.vary(base, self.row_serials[i], self.progress.number, self.settings.field_width / 2, spacing);
                    self.objects[index] = pair[0];
                    self.objects[index + 1] = pair[1];
                }
            }
        }
        self.constrainCamera();
        self.recycle();
    }

    pub fn coast(self: *Game, dt: f32) void {
        for (self.objects[0..self.settings.rows() * 2]) |*o| o.z -= self.settings.downhill_speed * dt;
        self.recycle();
    }

    fn recycle(self: *Game) void {
        // Recycle complete rows together, keeping spacing stable.
        for (0..self.settings.rows()) |i| {
            const index = i * 2;
            if (@max(self.objects[index].z, self.objects[index + 1].z) < -2) {
                const z = self.objects[index].z + course_length;
                self.row_serials[i] +%= @intCast(self.settings.rows());
                const spacing = course_length / @as(f32, @floatFromInt(self.settings.rows()));
                const base = rowPair(self.row_serials[i], z, spacing);
                const pair = course.vary(base, self.row_serials[i], self.progress.number, self.settings.field_width / 2, spacing);
                self.objects[index] = pair[0];
                self.objects[index + 1] = pair[1];
            }
        }
    }

    // Space may be pressed while lining up a nearby obstacle. Prefer an
    // already aligned target; otherwise allow one reachable by steering.
    // Actual collision at contact is still mandatory, so this cannot launch
    // a trick on clear snow or make the player jump sideways to an obstacle.
    pub fn launchCandidate(self: *const Game) ?usize {
        var aligned: ?usize = null;
        var reachable: ?usize = null;
        for (self.activeObjects(), 0..) |o, i| {
            if (!o.enabled or (o.kind != .ice and o.kind != .ramp)) continue;
            if (o.z <= 0 or o.z > self.settings.downhill_speed * trick_launch_window) continue;
            const delta = @abs(o.x - self.x);
            const radius = hitRadius(o.kind);
            if (delta < radius) {
                if (aligned == null or o.z < self.objects[aligned.?].z) aligned = i;
            } else if (delta < radius + self.settings.steering_speed * o.z / self.settings.downhill_speed) {
                if (reachable == null or o.z < self.objects[reachable.?].z) reachable = i;
            }
        }
        return aligned orelse reachable;
    }

    fn advanceLaunch(self: *Game, remainder: f32) void {
        const elapsed = std.math.clamp(remainder, 0, self.air);
        self.sequence.advance(elapsed);
        self.air -= elapsed;
    }

    fn beginFlight(self: *Game, keys: u32, from_ramp: bool, perform_trick: bool) void {
        self.armed_index = null;
        self.armed_keys = 0;
        self.events |= 1;
        self.air = if (from_ramp) ramp_air else self.settings.jump_duration;
        self.airtime = self.air;
        self.ramp_trick = from_ramp;
        self.spin_flight = false;
        self.sequence = tricks.Sequence.begin(false);
        self.sequence.result.ramp = from_ramp;
        self.animation_state.begin();
        self.pending_low_hit = 0;
        if (!perform_trick) return;
        const explicit = tricks.requested(keys);
        const kind = explicit orelse tricks.contextual(keys);
        self.requestTrick(kind);
        self.sequence.reverse_spin = explicit == null and tricks.direction(keys) == 2;
        // Keep early explicit overrides available for isolated test replays.
        self.sequence.automatic = from_ramp and explicit == null;
    }

    fn requestTrick(self: *Game, kind: tricks.Trick) void {
        const flight = physics.selectMove(.{ .remaining = self.air, .duration = self.airtime }, self.sequence, kind);
        self.air = flight.remaining;
        self.airtime = flight.duration;
        const early = self.airtime - self.air <= physics.early_selection;
        self.sequence.request(kind, self.air);
        if (early and self.sequence.active == kind) self.spin_flight = kind == .spin or kind == .double_spin;
    }

    pub fn activeObjects(self: *const Game) []const Object {
        return self.objects[0..self.settings.rows() * 2];
    }
    pub fn applySettings(self: *Game, settings: config.Settings) void {
        const changed_density = settings.rows() != self.settings.rows();
        self.settings = settings;
        self.x = std.math.clamp(self.x, -settings.field_width / 2, settings.field_width / 2);
        self.bank = std.math.clamp(self.bank, -settings.bankRadians(), settings.bankRadians());
        self.constrainCamera();
        if (changed_density) {
            self.armed_index = null;
            self.armed_keys = 0;
            self.objects = initialObjectsFor(settings.rows());
            self.row_serials = initialSerials();
            if (self.progress.number > 1) {
                const spacing = course_length / @as(f32, @floatFromInt(settings.rows()));
                for (0..settings.rows()) |i| {
                    const index = i * 2;
                    const pair = course.vary(.{ self.objects[index], self.objects[index + 1] }, self.row_serials[i], self.progress.number, settings.field_width / 2, spacing);
                    self.objects[index] = pair[0];
                    self.objects[index + 1] = pair[1];
                }
            }
            self.pending_low_hit = 0;
        }
    }
    fn constrainCamera(self: *Game) void {
        // A wider world must not put the board outside the viewport.
        // Follow more strongly only near the screen edges.
        const edge_limit = if (self.air > 0) camera_air_edge_limit else camera_edge_limit;
        // The original camera moves with the rider while the terrain banks.
        // A high follow setting keeps the rider near center without restricting
        // world-space steering. Lower tuning values retain wider screen travel.
        const limit = @min(edge_limit, @max(0.085, (1 - self.settings.camera_follow) * self.settings.field_width / 2));
        self.camera_x = std.math.clamp(self.camera_x, self.x - @min(limit, if (self.air > 0) @as(f32, 0.50) else 0.56), self.x + limit);
    }

    pub fn riderElevation(self: Game) f32 {
        if (self.air > 0) {
            if (self.spin_flight) return physics.spinDisplayElevation(self.air, self.airtime, self.ramp_trick, ramp.height);
            return collision.elevation(self.air, self.airtime, self.ramp_trick, ramp.height);
        }
        var lift: f32 = 0;
        for (self.activeObjects()) |o| if (o.enabled and o.kind == .ramp) {
            lift = @max(lift, ramp.lift(self.x, o.x, o.z));
        };
        return lift;
    }

    pub fn jumpHeight(self: Game) f32 {
        if (self.air <= 0) return 0;
        const progress = 1 - self.air / self.airtime;
        return 4 * progress * (1 - progress) * (if (self.ramp_trick) @as(f32, 120) else @as(f32, 85));
    }
};

test "near objects project lower and larger" {
    const cam: camera.Camera = .{};
    const near = cam.project(.{ .x = 0, .y = 0, .z = 0 }).?;
    const far = cam.project(.{ .x = 0, .y = 0, .z = 25 }).?;
    try std.testing.expect(near.y > far.y and near.pixels_per_unit > far.pixels_per_unit);
}

test "ramp launches without Space but does not award trick points" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 2;
    g.objects[0] = .{ .kind = .ramp, .x = 0, .z = 0.1 };
    g.update(0.05, 0);
    try std.testing.expect(g.air > 0);
    for (0..20) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 0), g.last_points);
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
    try std.testing.expect(g.x <= track_half_width and g.x > 1);
}

test "obstacle jump and pause freezes simulation" {
    var g: Game = .{};
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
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
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.05, jump);
    const air = g.air;
    g.update(0.05, jump);
    try std.testing.expect(g.air < air);
    try std.testing.expectApproxEqAbs(@as(f32, 1.8), g.distance, 0.0001);
}

test "camera follows smoothly and banks within limit" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    for (0..12) |_| g.update(0.05, right);
    try std.testing.expect(g.camera_x > 0 and g.camera_x < g.x);
    try std.testing.expect(g.bank < -0.20 and @abs(g.bank) <= bank_limit);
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
    try std.testing.expectEqual(@as(usize, 16), g.activeObjects().len);
    try std.testing.expectEqual(@as(u32, row_count), g.row_serials[0]);
    try std.testing.expect(g.objects[0].z > 60);
    try std.testing.expect(g.objects[1].z > g.objects[0].z);
    try std.testing.expect(g.objects[1].z - g.objects[0].z < row_spacing);
}

test "boulder jump can score a completed grab and only on landing" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 3;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.05, jump | tricks.grab_key);
    for (0..4) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 0), g.last_points);
    for (0..12) |_| g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 300), g.last_points);
    try std.testing.expect(g.message_time > 0);
}
test "crash on landing cancels trick points" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 3;
    g.air = 0.01;
    g.sequence = tricks.Sequence.begin(false);
    g.sequence.result.grabs = 1;
    g.sequence.result.actions = 1;
    g.objects[0] = .{ .kind = .tree, .x = 0, .z = 0.4 };
    g.update(0.05, 0);
    try std.testing.expect(g.crashed);
    try std.testing.expectEqual(@as(u32, 0), g.score);
}

test "grounded boulder contact ends run immediately and late jump cannot recover" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 4;
    g.score = 1500;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.016, 0);
    try std.testing.expect(g.crashed and g.pending_low_hit == 0);
    try std.testing.expect(g.events & 4 != 0);
    const distance = g.distance;
    g.update(0.016, jump);
    try std.testing.expect(g.crashed and g.air == 0);
    try std.testing.expectEqual(distance, g.distance);
    g.update(0, restart);
    try std.testing.expect(!g.crashed and g.score == 0 and g.progress.number == 1);
}
test "stump retains short late-jump grace" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 4;
    g.objects[0] = .{ .kind = .stump, .x = 0, .z = 0.1 };
    g.update(0.016, 0);
    try std.testing.expect(!g.crashed and g.pending_low_hit > 0);
    g.update(0.016, jump);
    try std.testing.expect(!g.crashed and g.air > 0 and g.pending_low_hit == 0);
}
test "space immediately before a boulder clears contact" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 4;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.05, jump);
    try std.testing.expect(!g.crashed and g.air > 0 and g.pending_low_hit == 0);
}
test "wider slope reaches sides quickly and camera leaves room to carve" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 4;
    for (0..60) |_| g.update(1.0 / 60.0, right);
    try std.testing.expectApproxEqAbs(track_half_width, g.x, 0.001);
    try std.testing.expect(g.x - g.camera_x > 0 and g.x - g.camera_x < 0.10);
    for (0..120) |_| g.update(1.0 / 60.0, left);
    try std.testing.expectApproxEqAbs(-track_half_width, g.x, 0.001);
}
test "course is spread laterally and staggered in depth" {
    const objects = initialObjects();
    var scenery_on_flank = false;
    for (0..row_count) |i| {
        const a = objects[i * 2];
        const b = objects[i * 2 + 1];
        try std.testing.expect(b.z > a.z and b.z - a.z < row_spacing);
        if (@abs(a.x) > track_half_width or @abs(b.x) > track_half_width) scenery_on_flank = true;
    }
    try std.testing.expect(scenery_on_flank);
}

test "wider carving keeps board on screen including airborne edges" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    for (0..60) |_| g.update(1.0 / 60.0, right);
    try std.testing.expectApproxEqAbs(track_half_width, g.x, 0.001);
    for (0..30) |i| {
        g.update(1.0 / 60.0, if (i == 0) right | jump else right);
        const cam = camera.Camera.following(g.camera_x);
        const board = cam.project(.{ .x = g.x, .y = g.riderElevation(), .z = 0 }).?;
        try std.testing.expect(board.x > 100 and board.x < width - 100);
    }
    for (0..120) |_| g.update(1.0 / 60.0, left);
    try std.testing.expectApproxEqAbs(-track_half_width, g.x, 0.001);
    const cam = camera.Camera.following(g.camera_x);
    const board = cam.project(.{ .x = g.x, .y = 0, .z = 0 }).?;
    try std.testing.expect(board.x > 100 and board.x < width - 100);
}

test "tuning updates simulation and survives restart" {
    var g: Game = .{};
    try std.testing.expectEqual(@as(usize, 16), g.activeObjects().len);
    var s = g.settings;
    s.set(.active_objects, 40);
    s.set(.downhill_speed, 25);
    s.set(.jump_duration, 1);
    g.applySettings(s);
    try std.testing.expectEqual(@as(usize, 40), g.activeObjects().len);
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.04, jump);
    try std.testing.expectApproxEqAbs(@as(f32, 1), g.distance, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0.964), g.air, 0.001);
    g.update(0, restart);
    try std.testing.expectEqual(@as(usize, 40), g.activeObjects().len);
    try std.testing.expectEqual(@as(f32, 25), g.settings.downhill_speed);
    try std.testing.expectEqual(@as(f32, 0), g.distance);
    g.applySettings(.{});
    try std.testing.expectEqual(@as(usize, 16), g.activeObjects().len);
}
test "density changes preserve score and spacing" {
    var g: Game = .{};
    g.score = 500;
    var s = g.settings;
    for ([_]f32{ 4, 16, 40 }) |count| {
        s.set(.active_objects, count);
        g.applySettings(s);
        try std.testing.expectEqual(@as(u32, 500), g.score);
        try std.testing.expectEqual(@as(usize, @intFromFloat(count)), g.activeObjects().len);
        const objects = g.activeObjects();
        for (1..objects.len) |i| try std.testing.expect(objects[i].z > objects[i-1].z);
    }
}

test "tree cannot be jumped and low obstacle can be cleared at apex" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    g.air = 0.35;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
    g.update(0.016, 0);
    try std.testing.expect(!g.crashed and g.pending_low_hit == 0);
    g.objects[0] = .{ .kind = .tree, .x = 0, .z = 0.1 };
    g.update(0.016, 0);
    try std.testing.expect(g.crashed);
}
test "jump buffer triggers on next grounded step only with nearby obstacle" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    g.air = 0.01;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 1.0 };
    g.update(0.016, jump);
    try std.testing.expectEqual(@as(f32, 0), g.air);
    g.update(0.016, 0);
    try std.testing.expect(g.air == 0 and g.armed_index != null);
    for (0..3) |_| g.update(0.016, 0);
    try std.testing.expect(g.air > 0.6);
}

test "boulder jumps and ramps share all six trick inputs and rewards" {
    const cases = [_]struct { key: u32, points: u32 }{
        .{ .key = tricks.spin_key, .points = 1000 },
        .{ .key = tricks.flip_key, .points = 1500 },
        .{ .key = tricks.grab_key, .points = 300 },
        .{ .key = tricks.edge_key, .points = 500 },
        .{ .key = tricks.double_spin_key, .points = 2500 },
        .{ .key = tricks.combo_key, .points = 3000 },
    };
    for (cases) |entry| {
        var rock: Game = .{};
        var launch: Game = .{};
        for (&rock.objects) |*o| o.x = 5;
        for (&launch.objects) |*o| o.x = 5;
        rock.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.1 };
        launch.objects[0] = .{ .kind = .ramp, .x = 0, .z = 0.1 };
        rock.update(0.01, jump | entry.key);
        launch.update(0.01, entry.key);
        try std.testing.expect(!rock.crashed and !launch.crashed);
        for (0..160) |_| {
            rock.update(0.01, 0);
            launch.update(0.01, 0);
        }
        try std.testing.expectEqual(entry.points, rock.last_points);
        try std.testing.expectEqual(entry.points, launch.last_points);
    }
}
test "steering around boulder does not require jump" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    g.objects[0] = .{ .kind = .ice, .x = 1, .z = 0.1 };
    g.update(0.016, 0);
    try std.testing.expect(!g.crashed and g.air == 0);
}

test "survival points advance level and level ten never finishes" {
    var g: Game = .{};
    for (&g.objects) |*o| o.enabled = false;
    g.score = 29999;
    for (0..12) |_| g.update(1.0 / 120.0, 0);
    try std.testing.expectEqual(@as(u32, 2), g.progress.number);
    g.progress.number = 9;
    g.score = 429999;
    g.update(1.0 / 120.0, 0);
    try std.testing.expectEqual(@as(u32, 10), g.progress.number);
    const distance = g.distance;
    g.update(1.0 / 120.0, 0);
    try std.testing.expect(g.distance > distance);
}


test "boulder clearance is continuous throughout the allowed launch window at 120 Hz" {
    const dt: f32 = 1.0 / 120.0;
    // Cover the entire launch, rise, apex and descent, including the old
    // gap after the 75 ms grace period and before physical clearance.
    for (0..54) |frames| {
        var g: Game = .{};
        for (&g.objects) |*o| o.x = 5;
        const lead = (@as(f32, @floatFromInt(frames)) + 0.5) * dt;
        g.objects[0] = .{ .kind = .ice, .x = 0, .z = lead * g.settings.downhill_speed };
        g.update(dt, jump);
        for (0..frames) |_| g.update(dt, 0);
        try std.testing.expect(g.objects[0].z <= 0);
        try std.testing.expect(!g.crashed and g.pending_low_hit == 0);
    }
}

test "press outside launch window does not prevent a boulder wipeout" {
    const dt: f32 = 1.0 / 120.0;
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 0.8 * g.settings.downhill_speed };
    g.update(dt, jump);
    for (0..100) |_| g.update(dt, 0);
    try std.testing.expect(g.crashed and g.air == 0);
}

test "reference camera tracking holds screen position without narrowing the slope" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    var lo: f32 = 800;
    var hi: f32 = 0;
    for (0..360) |i| {
        g.update(1.0 / 120.0, if (i < 120) right else left);
        const cam = camera.Camera.following(g.camera_x);
        const board = cam.project(.{ .x = g.x, .y = 0, .z = 0 }).?;
        lo = @min(lo, board.x);
        hi = @max(hi, board.x);
    }
    try std.testing.expectApproxEqAbs(-track_half_width, g.x, 0.001);
    try std.testing.expect(hi - lo < 80);
}

test "every threshold advances and wipeout restart restores first level" {
    var g: Game = .{};
    for (level.targets[0..9], 0..) |threshold, i| {
        g.progress.number = @intCast(i + 1);
        g.score = threshold - 1;
        for (&g.objects) |*o| o.enabled = false;
        for (0..12) |_| g.update(1.0 / 120.0, 0);
        try std.testing.expectEqual(@as(u32, @intCast(i + 2)), g.progress.number);
    }
    g.score = 1000000;
    g.update(0.05, 0);
    try std.testing.expectEqual(@as(u32, 10), g.progress.number);
    g.objects[0] = .{ .kind = .ice, .x = g.x, .z = 0.1 };
    g.update(0.05, 0);
    try std.testing.expect(g.crashed);
    g.update(0, restart);
    try std.testing.expect(!g.crashed and g.progress.number == 1 and g.score == 0);
}

test "Space alone and Space plus arrows perform tricks on blue ice mounds and ramps" {
    const cases = [_]struct { keys: u32, move: tricks.Trick, points: u32 }{
        .{ .keys = jump, .move = .flip, .points = 1500 },
        .{ .keys = jump | left, .move = .spin, .points = 1000 },
        .{ .keys = jump | right, .move = .spin, .points = 1000 },
    };
    for ([_]Kind{ .ice, .ramp }) |kind| {
        for (cases) |entry| {
            var g: Game = .{};
            for (&g.objects) |*o| o.x = 5;
            g.objects[0] = .{ .kind = kind, .x = 0, .z = 0.1 };
            g.update(1.0 / 120.0, entry.keys);
            try std.testing.expect(!g.crashed and g.air > 0);
            try std.testing.expectEqual(@as(?tricks.Trick, entry.move), g.sequence.active);
            try std.testing.expectEqual(kind == .ramp, g.ramp_trick);
            try std.testing.expectEqual(entry.keys & right != 0, g.sequence.reverse_spin);
            for (0..150) |_| g.update(1.0 / 120.0, 0);
            try std.testing.expect(!g.crashed and g.air == 0);
            try std.testing.expectEqual(entry.points, g.last_points);
        }
    }
}
test "Space on ramp approach starts ramp flight once and preserves chosen trick" {
    var g: Game = .{};
    for (&g.objects) |*o| o.x = 5;
    g.objects[0] = .{ .kind = .ramp, .x = 0, .z = ramp.length * 0.75 };
    g.update(1.0 / 120.0, jump);
    try std.testing.expect(g.air == 0 and g.armed_index != null);
    for (0..8) |_| g.update(1.0 / 120.0, 0);
    try std.testing.expect(g.ramp_trick and g.sequence.active == .flip);
    for (0..140) |_| g.update(1.0 / 120.0, 0);
    try std.testing.expectEqual(@as(u32, 1500), g.last_points);
    try std.testing.expectEqual(@as(u32, 1), g.last_result.actions);
}

test "empty snow and misaligned obstacles cannot launch or score tricks" {
    for ([_]u32{ jump, jump | left, jump | right, jump | tricks.combo_key }) |keys| {
        for ([_]Kind{ .ice, .ramp }) |kind| {
            var g: Game = .{};
            for (&g.objects) |*o| o.enabled = false;
            g.objects[0] = .{ .kind = kind, .x = 1, .z = 0.5 };
            g.update(1.0 / 120.0, keys);
            try std.testing.expect(g.air == 0 and g.events & 1 == 0);
            g.objects[0].enabled = false;
            for (0..120) |_| g.update(1.0 / 120.0, keys);
            try std.testing.expect(g.air == 0 and g.last_points == 0 and g.events & 8 == 0);
        }
    }
}
test "too early Space is ignored even on a centered ramp" {
    var g: Game = .{};
    for (&g.objects) |*o| o.enabled = false;
    g.objects[0] = .{ .kind = .ramp, .x = 0, .z = 10 };
    g.update(1.0 / 120.0, jump);
    try std.testing.expect(g.air == 0 and g.events & 1 == 0);
    for (0..180) |_| g.update(1.0 / 120.0, 0);
    try std.testing.expect(g.last_points == 0 and !g.crashed);
}

test "Space arms contact without airborne movement before boulder or ramp" {
    const dt: f32 = 1.0 / 120.0;
    for ([_]Kind{ .ice, .ramp }) |kind| {
        var g: Game = .{};
        for (&g.objects) |*o| o.enabled = false;
        g.objects[0] = .{ .kind = kind, .x = 0, .z = 1.8 };
        g.update(dt, jump);
        try std.testing.expect(g.armed_index == 0 and g.air == 0);
        try std.testing.expect(g.events & 1 == 0);
        for (0..9) |_| {
            g.update(dt, 0);
            try std.testing.expect(g.air == 0);
            if (kind == .ice) try std.testing.expectEqual(@as(f32, 0), g.riderElevation());
        }
        for (0..4) |_| g.update(dt, 0);
        try std.testing.expect(g.air > 0 and g.events & 1 != 0);
        try std.testing.expect(g.armed_index == null);
        const initial_height = g.riderElevation();
        for (0..12) |_| g.update(dt, 0);
        try std.testing.expect(g.riderElevation() > initial_height);
        for (0..120) |_| g.update(dt, 0);
        try std.testing.expectEqual(@as(f32, 0), g.riderElevation());
        try std.testing.expectEqual(@as(u32, 1500), g.last_points);
    }
}
test "steering away after arming cancels trick at contact" {
    var g: Game = .{};
    for (&g.objects) |*o| o.enabled = false;
    g.objects[0] = .{ .kind = .ice, .x = 0, .z = 3 };
    g.update(1.0 / 120.0, jump);
    try std.testing.expect(g.armed_index != null);
    g.x = 1;
    for (0..30) |_| g.update(1.0 / 120.0, 0);
    try std.testing.expect(g.armed_index == null and g.air == 0 and !g.crashed and g.last_points == 0);
}

test "early Space while steering into obstacle arms and launches only at contact" {
    const dt: f32 = 1.0 / 120.0;
    for ([_]Kind{ .ice, .ramp }) |kind| {
        var g: Game = .{};
        for (&g.objects) |*o| o.enabled = false;
        g.objects[0] = .{ .kind = kind, .x = 0.6, .z = 5.4 };
        g.update(dt, jump | right);
        try std.testing.expect(g.armed_index == 0 and g.air == 0);
        for (0..22) |_| g.update(dt, right);
        for (0..12) |_| g.update(dt, 0);
        try std.testing.expect(g.air == 0);
        for (0..6) |_| g.update(dt, 0);
        try std.testing.expect(g.air > 0 and !g.crashed);
        try std.testing.expectEqual(@as(?tricks.Trick, .spin), g.sequence.active);
        for (0..150) |_| g.update(dt, 0);
        try std.testing.expectEqual(@as(u32, 1000), g.last_points);
    }
}
