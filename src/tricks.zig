const std = @import("std");

pub const spin_key: u32 = 32;
pub const flip_key: u32 = 64;
pub const grab_key: u32 = 128;
pub const double_spin_key: u32 = 256;
pub const Trick = enum { spin, flip, grab, double_spin };

pub fn requested(keys: u32) ?Trick {
    if (keys & double_spin_key != 0) return .double_spin;
    if (keys & flip_key != 0) return .flip;
    if (keys & grab_key != 0) return .grab;
    if (keys & spin_key != 0) return .spin;
    return null;
}

pub fn duration(kind: Trick) f32 {
    return switch (kind) {
        .spin, .flip => 0.36,
        .grab => 0.20,
        .double_spin => 0.64,
    };
}

pub const Result = struct {
    spins: u32 = 0,
    flips: u32 = 0,
    grabs: u32 = 0,
    actions: u32 = 0,
    ramp: bool = false,

    pub fn multiplier(self: Result) u32 {
        return @max(1, @min(self.actions, 3));
    }
    pub fn points(self: Result) u32 {
        const base = self.spins * 1000 + self.flips * 1500 + self.grabs * 500;
        return base * self.multiplier() + if (self.ramp) @as(u32, 2500) else 0;
    }
};

pub const Sequence = struct {
    active: ?Trick = null,
    queued: ?Trick = null,
    elapsed: f32 = 0,
    automatic: bool = false,
    result: Result = .{},

    pub fn begin(ramp: bool) Sequence {
        return .{
            .active = if (ramp) .spin else null,
            .automatic = ramp,
            .result = .{ .ramp = ramp },
        };
    }

    pub fn request(self: *Sequence, kind: Trick, remaining: f32) void {
        if (self.active) |active| {
            if (self.automatic and self.elapsed <= 0.10 and duration(kind) <= remaining) {
                self.active = kind;
                self.elapsed = 0;
                self.automatic = false;
                return;
            }
            if (self.queued == null and duration(active) - self.elapsed + duration(kind) <= remaining) {
                self.queued = kind;
            }
        } else if (duration(kind) <= remaining) {
            self.active = kind;
            self.elapsed = 0;
            self.automatic = false;
        }
    }

    pub fn advance(self: *Sequence, dt: f32) void {
        var left = dt;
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
        };
    }
};

test "automatic ramp spin and air bonus" {
    var sequence = Sequence.begin(true);
    sequence.advance(0.40);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.spins);
    try std.testing.expectEqual(@as(u32, 3500), sequence.result.points());
}
test "720 replaces default spin and counts two revolutions" {
    var sequence = Sequence.begin(true);
    sequence.request(.double_spin, 0.85);
    sequence.advance(0.65);
    try std.testing.expectEqual(@as(u32, 2), sequence.result.spins);
    try std.testing.expectEqual(@as(u32, 4500), sequence.result.points());
}
test "queue completes two actions with combo multiplier" {
    var sequence = Sequence.begin(false);
    sequence.request(.spin, 0.85);
    sequence.advance(0.12);
    sequence.request(.flip, 0.73);
    sequence.advance(0.60);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.spins);
    try std.testing.expectEqual(@as(u32, 1), sequence.result.flips);
    try std.testing.expectEqual(@as(u32, 5000), sequence.result.points());
}
test "reject tricks that cannot fit and never score unfinished tricks" {
    var sequence = Sequence.begin(false);
    sequence.request(.double_spin, 0.55);
    try std.testing.expect(sequence.active == null);
    sequence.request(.flip, 0.55);
    sequence.advance(0.15);
    sequence.request(.spin, 0.20);
    try std.testing.expect(sequence.queued == null);
    try std.testing.expectEqual(@as(u32, 0), sequence.result.points());
}
test "animation frame selection uses both revolutions" {
    var sequence = Sequence.begin(false);
    sequence.request(.double_spin, 0.85);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
    sequence.advance(0.18);
    try std.testing.expectEqual(@as(?u32, 5), sequence.pose());
    sequence.advance(0.16);
    try std.testing.expectEqual(@as(?u32, 4), sequence.pose());
}
