const std = @import("std");

pub const edge_key: u32 = 8192;
pub const spin_key: u32 = 32;
pub const flip_key: u32 = 64;
pub const grab_key: u32 = 128;
pub const double_spin_key: u32 = 256;
pub const combo_key: u32 = 512;
pub const takeoff_time: f32 = 0.025;
pub const settle_time: f32 = 0.025;
pub const Trick = enum { spin, flip, grab, edge, double_spin, double_flip_grab };

pub fn requested(keys: u32) ?Trick {
    if (keys & edge_key != 0) return .edge;
    if (keys & combo_key != 0) return .double_flip_grab;
    if (keys & double_spin_key != 0) return .double_spin;
    if (keys & flip_key != 0) return .flip;
    if (keys & grab_key != 0) return .grab;
    if (keys & spin_key != 0) return .spin;
    return null;
}

// A Space edge carries a snapshot of the arrow keys when the host supplies
// one; native/replay inputs can simply combine Space with held left/right.
pub const direction_captured: u32 = 4096;
pub fn direction(keys: u32) u32 {
    return if (keys & direction_captured != 0) (keys >> 10) & 3 else keys & 3;
}
pub const up: u32 = 1 << 14;
pub const down: u32 = 1 << 15;
pub fn contextual(keys: u32) Trick {
    const d = direction(keys);
    const lateral = d == 1 or d == 2;
    if (keys & down != 0) return if (lateral) .edge else .grab;
    if (keys & up != 0) return if (lateral) .double_spin else .double_flip_grab;
    return if (lateral) .spin else .flip;
}

pub fn duration(kind: Trick) f32 {
    return switch (kind) {
        .spin => 0.60,
        .flip => 0.60,
        .grab, .edge => 0.32,
        .double_spin => 1.20,
        .double_flip_grab => 1.15,
    };
}

pub const Result = struct {
    spins: u32 = 0,
    flips: u32 = 0,
    grabs: u32 = 0,
    edges: u32 = 0,
    huge: u32 = 0,
    jumps: u32 = 0,
    actions: u32 = 0,
    ramp: bool = false,

    pub fn name(self: Result) [:0]const u8 {
        if (self.jumps > 0) return "Double Backflip to Tail Grab";
        if (self.huge > 0) return "Huge 720";
        if (self.edges > 0) return "Edge Grab";
        if (self.grabs > 0) return "Tail Grab";
        if (self.flips > 0) return "Backflip";
        return "360 Spin";
    }

    pub fn points(self: Result) u32 {
        return self.huge * 500 + self.edges * 500 + self.spins * 1000 + self.flips * 1500 + self.grabs * 300 + self.jumps * 3000;
    }
};

pub const Sequence = struct {
    active: ?Trick = null,
    queued: ?Trick = null,
    elapsed: f32 = 0,
    delay: f32 = 0,
    automatic: bool = false,
    reverse_spin: bool = false,
    result: Result = .{},

    pub fn begin(ramp: bool) Sequence {
        return .{
            .active = if (ramp) .spin else null,
            .automatic = ramp,
            .delay = takeoff_time,
            .result = .{ .ramp = ramp },
        };
    }

    pub fn request(self: *Sequence, kind: Trick, remaining: f32) void {
        if (self.active) |active| {
            if (self.automatic and self.elapsed <= 0.10 and duration(kind) + self.delay <= remaining) {
                self.active = kind;
                self.elapsed = 0;
                self.automatic = false;
                return;
            }
            if (self.queued == null and self.delay + duration(active) - self.elapsed + duration(kind) <= remaining) {
                self.queued = kind;
            }
        } else if (duration(kind) + self.delay <= remaining) {
            self.active = kind;
            self.elapsed = 0;
            self.automatic = false;
        }
    }

    pub fn advance(self: *Sequence, dt: f32) void {
        const delay_step = @min(dt, self.delay);
        self.delay -= delay_step;
        var left = dt - delay_step;
        if (left <= 0) return;
        while (self.active) |kind| {
            const step = @min(left, duration(kind) - self.elapsed);
            self.elapsed += step;
            left -= step;
            if (self.elapsed < duration(kind) - 0.000001) return;
            switch (kind) {
                .spin => self.result.spins += 1,
                .double_spin => {
                    self.result.spins += 2;
                    self.result.huge += 1;
                },
                .edge => self.result.edges += 1,
                .flip => self.result.flips += 1,
                .grab => self.result.grabs += 1,
                .double_flip_grab => self.result.jumps += 1,
            }
            self.result.actions += 1;
            self.active = self.queued;
            self.queued = null;
            self.elapsed = 0;
            self.automatic = false;
            if (left <= 0) return;
        }
    }

    // Frame IDs are stable IDs from atlas.json; phases are tuned approximations.
    pub fn pose(self: Sequence) ?u32 {
        if (self.delay > 0) return null;
        const kind = self.active orelse return null;
        const progress = std.math.clamp(self.elapsed / duration(kind), 0, 0.9999);
        return switch (kind) {
            .grab => 10,
            .edge => 4,
            .spin, .double_spin => blk: {
                const cycles: f32 = if (kind == .double_spin) 2 else 1;
                const phase = progress * cycles;
                const p = phase - @floor(phase);
                // 24 fps reference samples: longer rear and side holds,
                // brief front and opposite side, then rear-facing recovery.
                break :blk if (p < 0.24) @as(u32, 4) else if (p < 0.60) (if (self.reverse_spin) @as(u32, 6) else 7) else if (p < 0.67) 5 else if (p < 0.74) (if (self.reverse_spin) @as(u32, 7) else 6) else 4;
            },
            .flip => blk: {
                const frames = [_]u32{ 10, 8, 9, 11 };
                const index: usize = @intFromFloat(progress * 4);
                break :blk frames[index];
            },
            .double_flip_grab => blk: {
                // The recording shows a diagonal board between the two
                // inversion cycles, not a generic crouch at the end.
                break :blk if (progress < 0.12) @as(u32, 8) else if (progress < 0.29) 9 else if (progress < 0.40) 11 else if (progress < 0.58) 10 else if (progress < 0.69) 8 else if (progress < 0.91) 9 else 11;
            },
        };
    }
};

test "automatic ramp spin waits through takeoff and completes at calibrated time" {
    var sequence = Sequence.begin(true);
    sequence.advance(0.01);
    try std.testing.expect(sequence.pose() == null);
    sequence.advance(0.50);
    try std.testing.expectEqual(@as(u32, 0), sequence.result.spins);
    sequence.advance(0.20);
    try std.testing.expectEqual(@as(u32, 1000), sequence.result.points());
}
test "720 and double flip grab use shared sequences" {
    var sequence = Sequence.begin(false);
    sequence.request(.double_spin, 1.5);
    sequence.advance(1.29);
    try std.testing.expectEqual(@as(u32, 2), sequence.result.spins);
    sequence = Sequence.begin(true);
    sequence.request(.double_flip_grab, 1.5);
    sequence.advance(1.10);
    try std.testing.expectEqual(@as(?u32, 11), sequence.pose());
    try std.testing.expectEqual(@as(u32, 0), sequence.result.jumps);
    sequence.advance(0.14);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.jumps);
}
test "queue completes two actions with additive base points" {
    var sequence = Sequence.begin(false);
    sequence.request(.spin, 1.5);
    sequence.advance(0.20);
    sequence.request(.flip, 1.3);
    sequence.advance(1.15);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.spins);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.flips);
    try std.testing.expectEqual(@as(u32, 2500), sequence.result.points());
}
test "late requests cannot score unfinished moves" {
    var sequence = Sequence.begin(false);
    sequence.request(.double_spin, 0.55);
    try std.testing.expect(sequence.active == null);
    sequence.request(.flip, 0.8);
    sequence.advance(0.15);
    sequence.request(.spin, 0.20);
    try std.testing.expect(sequence.queued == null);
    try std.testing.expectEqual(@as(u32, 0), sequence.result.points());
}
test "spin holds measured asymmetric poses and returns rear-facing" {
    var sequence = Sequence.begin(false);
    sequence.request(.spin, 0.9);
    sequence.advance(0.10);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
    sequence.advance(0.17);
    try std.testing.expectEqual(@as(?u32, 7), sequence.pose());
    sequence.advance(0.13);
    try std.testing.expectEqual(@as(?u32, 5), sequence.pose());
    sequence.advance(0.04);
    try std.testing.expectEqual(@as(?u32, 6), sequence.pose());
    sequence.advance(0.12);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
}

test "Space selects flip or directional spin from captured arrow keys" {
    try std.testing.expectEqual(Trick.flip, contextual(8));
    try std.testing.expectEqual(Trick.spin, contextual(8 | 1));
    try std.testing.expectEqual(Trick.spin, contextual(8 | 2));
    try std.testing.expectEqual(Trick.flip, contextual(8 | 3));
    try std.testing.expectEqual(Trick.flip, contextual(8 | 1 | direction_captured));
    try std.testing.expectEqual(@as(u32, 2), direction(8 | direction_captured | (2 << 10)));
}
