const std = @import("std");
// Level 7 threshold is a provisional interpolation. Level 10 has no limit.
pub const targets = [_]u32{ 30000, 70000, 120000, 170000, 220000, 260000, 300000, 350000, 430000, 0 };
pub const Progress = struct {
    number: u32 = 1,
    banner_time: f32 = 2,

    pub fn target(self: Progress) u32 {
        return targets[@as(usize, @intCast(self.number - 1))];
    }
    pub fn advance(self: *Progress, score: u32, dt: f32) bool {
        self.banner_time = @max(0, self.banner_time - dt);
        const old = self.number;
        while (self.number < targets.len and score >= self.target()) self.number += 1;
        if (self.number != old) self.banner_time = 2;
        return self.number != old;
    }
};

test "score thresholds advance automatically through ten levels without a final exit" {
    var p: Progress = .{};
    try std.testing.expect(!p.advance(29999, 0.05));
    for (targets[0..9], 0..) |target, i| {
        try std.testing.expect(p.advance(target, 0.05));
        try std.testing.expectEqual(@as(u32, @intCast(i + 2)), p.number);
    }
    try std.testing.expectEqual(@as(u32, 0), p.target());
    try std.testing.expect(!p.advance(1000000, 0.05));
    try std.testing.expectEqual(@as(u32, 10), p.number);
}
