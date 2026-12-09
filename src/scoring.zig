const std = @import("std");
const tricks = @import("tricks.zig");
const Category = enum { spin, flip, grab, jump, mixed };
pub const Award = struct { points: u32 = 0, multiplier: u32 = 1 };

// The footage establishes base values and multipliers up to five, but not
// the exact streak rule. Consecutive successful landings of the same
// category are our explicit provisional interpretation.
pub const Streak = struct {
    previous: ?Category = null,
    count: u32 = 0,
    pub fn award(self: *Streak, result: tricks.Result) Award {
        const base = result.points();
        if (base == 0) {
            self.* = .{};
            return .{};
        }
        const types = @as(u32, @intFromBool(result.spins > 0)) + @as(u32, @intFromBool(result.flips > 0)) + @as(u32, @intFromBool(result.grabs > 0)) + @as(u32, @intFromBool(result.jumps > 0));
        const category: Category = if (types > 1) .mixed else if (result.spins > 0) .spin else if (result.flips > 0) .flip else if (result.grabs > 0) .grab else .jump;
        self.count = if (self.previous == category) @min(5, self.count + 1) else 1;
        self.previous = category;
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

test "observed base rewards and provisional streak up to five" {
    var s: Streak = .{};
    for (1..7) |i| {
        const a = s.award(.{ .spins = 1 });
        try std.testing.expectEqual(@as(u32, @intCast(@min(i, 5))) * 1000, a.points);
    }
    try std.testing.expectEqual(@as(u32, 300), s.award(.{ .grabs = 1 }).points);
    try std.testing.expectEqual(@as(u32, 600), s.award(.{ .grabs = 1 }).points);
    try std.testing.expectEqual(@as(u32, 3000), s.award(.{ .jumps = 1, .ramp = true }).points);
    try std.testing.expectEqual(@as(u32, 0), s.award(.{}).points);
    try std.testing.expectEqual(@as(u32, 1500), s.award(.{ .flips = 1 }).points);
}
test "fractional survival scoring is consistent across fixed steps" {
    for ([_]u32{ 1, 9, 10 }) |level| {
        var s: Survival = .{};
        var total: u32 = 0;
        for (0..120) |_| total += s.advance(level, 1.0 / 120.0);
        try std.testing.expectEqual(@as(u32, @intFromFloat(survivalRate(level))), total);
    }
}
