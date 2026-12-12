const std = @import("std");
const tricks = @import("tricks.zig");
pub const Award = struct { points: u32 = 0, multiplier: u32 = 1 };

// A chain spans different trick types (17–25s in bonus.mkv).
// Estimate the timeout from landing gaps. Nine is the highest observed.
pub const Streak = struct {
    count: u32 = 0,
    remaining: f32 = 0,

    pub fn advance(self: *Streak, dt: f32) void {
        self.remaining = @max(0, self.remaining - dt);
        if (self.remaining == 0) self.count = 0;
    }

    pub fn award(self: *Streak, result: tricks.Result) Award {
        const base = result.points();
        if (base == 0) {
            self.* = .{};
            return .{};
        }
        self.remaining = 2.5;
        self.count = @min(9, self.count + 1);
        return .{ .points = base * self.count, .multiplier = self.count };
    }
};

// Rates inferred from sampled score deltas: level 9 ~1600/s, level 10 ~16/s.
// Other levels provisionally use the conservative rate. Carry fractions.
pub fn survivalRate(level: u32) f64 {
    return if (level == 9) 1600 else 16;
}
pub const Survival = struct {
    fraction: f64 = 0,
    pub fn advance(self: *Survival, level: u32, dt: f32) u32 {
        self.fraction += survivalRate(level) * @as(f64, dt);
        const points: u32 = @intFromFloat(self.fraction + 0.000001);
        self.fraction = @max(0, self.fraction - @as(f64, @floatFromInt(points)));
        return points;
    }
};

test "recorded mixed chain and timeout" {
    var s: Streak = .{};
    try std.testing.expectEqual(@as(u32, 1500), s.award(.{ .flips = 1 }).points);
    s.advance(2.6);
    try std.testing.expectEqual(@as(u32, 3000), s.award(.{ .jumps = 1 }).points);
    const chain = [_]tricks.Result{ .{ .spins = 1 }, .{ .spins = 1 }, .{ .flips = 1 }, .{ .flips = 1 }, .{ .spins = 1 } };
    for (chain, [_]u32{ 2000, 3000, 6000, 7500, 6000 }) |move, expected| {
        s.advance(1.9);
        try std.testing.expectEqual(expected, s.award(move).points);
    }
    _ = s.award(.{ .edges = 1 });
    _ = s.award(.{ .grabs = 1 });
    try std.testing.expectEqual(@as(u32, 22500), s.award(.{ .spins = 2, .huge = 1 }).points);
}
test "fractional survival scoring is consistent across fixed steps" {
    for ([_]u32{ 1, 9, 10 }) |level| {
        var s: Survival = .{};
        var total: u32 = 0;
        for (0..120) |_| total += s.advance(level, 1.0 / 120.0);
        try std.testing.expectEqual(@as(u32, @intFromFloat(survivalRate(level))), total);
    }
}
