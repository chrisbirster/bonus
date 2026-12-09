const std = @import("std");

pub const spin_key: u32 = 32;
pub const flip_key: u32 = 64;
pub const grab_key: u32 = 128;
pub const double_spin_key: u32 = 256;
pub const combo_key: u32 = 512;
pub const takeoff_time: f32 = 0.08;
pub const settle_time: f32 = 0.08;
pub const Trick = enum { spin, flip, grab, double_spin, double_flip_grab };

pub fn requested(keys: u32) ?Trick {
    if (keys & combo_key != 0) return .double_flip_grab;
    if (keys & double_spin_key != 0) return .double_spin;
    if (keys & flip_key != 0) return .flip;
    if (keys & grab_key != 0) return .grab;
    if (keys & spin_key != 0) return .spin;
    return null;
}

pub fn duration(kind: Trick) f32 {
    return switch (kind) {
        .spin => 0.65,
        .flip => 0.60,
        .grab => 0.32,
        .double_spin => 1.20,
        .double_flip_grab => 1.25,
    };
}

pub const Result = struct {
    spins: u32 = 0,
    flips: u32 = 0,
    grabs: u32 = 0,
    jumps: u32 = 0,
    actions: u32 = 0,
    ramp: bool = false,

    pub fn multiplier(self: Result) u32 {
        return @max(1, @min(self.actions, 3));
    }
    pub fn points(self: Result) u32 {
        const base = self.spins * 1000 + self.flips * 1500 + self.grabs * 500 + self.jumps * 3000;
        return base * self.multiplier() + if (self.ramp) @as(u32, 2500) else 0;
    }
};

pub const Sequence = struct {
    active: ?Trick = null,
    queued: ?Trick = null,
    elapsed: f32 = 0,
    delay: f32 = 0,
    automatic: bool = false,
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
                .double_spin => self.result.spins += 2,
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
            .grab => 4,
            .spin, .double_spin => blk: {
                const cycles: f32 = if (kind == .double_spin) 2 else 1;
                const phase = progress * cycles;
                const index: usize = @intFromFloat((phase - @floor(phase)) * 4);
                const frames = [_]u32{ 4, 7, 5, 6 };
                break :blk frames[index];
            },
            .flip => blk: {
                const frames = [_]u32{ 8, 9, 11, 10 };
                const index: usize = @intFromFloat(progress * 4);
                break :blk frames[index];
            },
            .double_flip_grab => blk: {
                // The recording shows two inversion cycles before landing.
                // The atlas lacks a dedicated tail-grab; use the existing crouched grab.
                if (progress >= 0.88) break :blk 4;
                const phase = progress / 0.88 * 2;
                const index: usize = @intFromFloat((phase - @floor(phase)) * 4);
                const frames = [_]u32{ 8, 9, 11, 10 };
                break :blk frames[@min(index, 3)];
            },
        };
    }
};

test "automatic ramp spin waits through takeoff and completes at calibrated time" {
    var sequence = Sequence.begin(true);
    sequence.advance(0.04);
    try std.testing.expect(sequence.pose() == null);
    sequence.advance(0.50);
    try std.testing.expectEqual(@as(u32, 0), sequence.result.spins);
    sequence.advance(0.20);
    try std.testing.expectEqual(@as(u32, 3500), sequence.result.points());
}
test "720 and double flip grab use shared sequences" {
    var sequence = Sequence.begin(false);
    sequence.request(.double_spin, 1.5);
    sequence.advance(1.29);
    try std.testing.expectEqual(@as(u32, 2), sequence.result.spins);
    sequence = Sequence.begin(true);
    sequence.request(.double_flip_grab, 1.5);
    sequence.advance(1.20);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
    try std.testing.expectEqual(@as(u32, 0), sequence.result.jumps);
    sequence.advance(0.14);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.jumps);
}
test "queue completes two actions with combo multiplier" {
    var sequence = Sequence.begin(false);
    sequence.request(.spin, 1.5);
    sequence.advance(0.20);
    sequence.request(.flip, 1.3);
    sequence.advance(1.15);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.spins);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.flips);
    try std.testing.expectEqual(@as(u32, 5000), sequence.result.points());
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
test "spin holds distinct poses in order" {
    var sequence = Sequence.begin(false);
    sequence.request(.spin, 0.9);
    sequence.advance(0.10);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
    sequence.advance(0.17);
    try std.testing.expectEqual(@as(?u32, 7), sequence.pose());
    sequence.advance(0.17);
    try std.testing.expectEqual(@as(?u32, 5), sequence.pose());
    sequence.advance(0.17);
    try std.testing.expectEqual(@as(?u32, 6), sequence.pose());
}
