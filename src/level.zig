const std = @import("std");
pub const targets = [_]u32{ 30000, 70000, 120000, 170000, 220000, 260000 };
pub const gate_distance: f32 = 32;
pub const gate_half_width: f32 = 0.65;

pub const Progress = struct {
    number: u32 = 1,
    gate_z: f32 = 0,
    gate_active: bool = false,
    completed: bool = false,
    banner_time: f32 = 0,

    pub fn target(self: Progress) u32 {
        return targets[@as(usize, @intCast(self.number - 1))];
    }
    pub fn advance(self: *Progress, score: u32, distance: f32, previous_x: f32, x: f32, dt: f32) bool {
        self.banner_time = @max(0, self.banner_time - dt);
        if (self.completed) return false;
        if (!self.gate_active) {
            if (score >= self.target()) {
                self.gate_active = true;
                self.gate_z = gate_distance;
            }
            return false;
        }
        const previous = self.gate_z;
        self.gate_z -= distance;
        if (self.gate_z > 0) return false;
        const fraction = std.math.clamp(previous / @max(distance, 0.00001), 0, 1);
        const crossing_x = previous_x + (x - previous_x) * fraction;
        if (@abs(crossing_x) > gate_half_width) {
            self.gate_z = gate_distance;
            return false;
        }
        self.gate_active = false;
        if (self.number == targets.len) {
            self.completed = true;
        } else {
            self.number += 1;
            self.banner_time = 2;
        }
        return true;
    }
};

test "score unlocks exit, missed exit repeats, passage advances" {
    var p: Progress = .{};
    try std.testing.expect(!p.advance(29999, 1, 0, 0, 0.05));
    try std.testing.expect(!p.gate_active);
    try std.testing.expect(!p.advance(30000, 1, 0, 0, 0.05));
    try std.testing.expect(p.gate_active and p.number == 1);
    try std.testing.expect(!p.advance(30000, gate_distance, gate_half_width + 1, 2, 0.05));
    try std.testing.expect(p.gate_active and p.number == 1);
    try std.testing.expect(p.advance(30000, gate_distance, 0, 0, 0.05));
    try std.testing.expectEqual(@as(u32, 2), p.number);
}
test "sixth exit completes the game" {
    var p: Progress = .{ .number = 6 };
    _ = p.advance(260000, 1, 0, 0, 0.05);
    try std.testing.expect(p.advance(260000, gate_distance, 0, 0, 0.05));
    try std.testing.expect(p.completed);
}
