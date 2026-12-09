const std = @import("std");

// Explicit numeric IDs keep the WASM interface stable across Zig versions.
pub const Key = enum(u32) {
    tree_scale = 0,
    stump_scale = 1,
    boulder_scale = 2,
    bank_degrees = 3,
    field_width = 4,
    steering_speed = 5,
    downhill_speed = 6,
    active_objects = 7,
    jump_duration = 8,
    camera_follow = 9,

    pub fn fromId(id: u32) ?Key {
        return switch (id) {
            0 => .tree_scale,
            1 => .stump_scale,
            2 => .boulder_scale,
            3 => .bank_degrees,
            4 => .field_width,
            5 => .steering_speed,
            6 => .downhill_speed,
            7 => .active_objects,
            8 => .jump_duration,
            9 => .camera_follow,
            else => null,
        };
    }
};
pub const Settings = struct {
    tree_scale: f32 = 1.5,
    stump_scale: f32 = 1.5,
    boulder_scale: f32 = 1.75,
    bank_degrees: f32 = 0.30 * 180 / std.math.pi,
    field_width: f32 = 4.4,
    steering_speed: f32 = 3.1,
    downhill_speed: f32 = 18.0,
    active_objects: f32 = 16.0,
    jump_duration: f32 = 0.7,
    camera_follow: f32 = 0.42,

    pub fn get(self: Settings, key: Key) f32 {
        return switch (key) {
            .tree_scale => self.tree_scale,
            .stump_scale => self.stump_scale,
            .boulder_scale => self.boulder_scale,
            .bank_degrees => self.bank_degrees,
            .field_width => self.field_width,
            .steering_speed => self.steering_speed,
            .downhill_speed => self.downhill_speed,
            .active_objects => self.active_objects,
            .jump_duration => self.jump_duration,
            .camera_follow => self.camera_follow,
        };
    }
    pub fn set(self: *Settings, key: Key, value: f32) void {
        if (!std.math.isFinite(value)) return;
        switch (key) {
            .tree_scale => self.tree_scale = std.math.clamp(value, 0.5, 3.0),
            .stump_scale => self.stump_scale = std.math.clamp(value, 0.5, 3.0),
            .boulder_scale => self.boulder_scale = std.math.clamp(value, 0.5, 3.0),
            .bank_degrees => self.bank_degrees = std.math.clamp(value, 0.0, 40.0),
            .field_width => self.field_width = std.math.clamp(value, 2.0, 12.0),
            .steering_speed => self.steering_speed = std.math.clamp(value, 1.0, 7.0),
            .downhill_speed => self.downhill_speed = std.math.clamp(value, 5.0, 40.0),
            .active_objects => self.active_objects = @round(std.math.clamp(value, 4, 40) / 2) * 2,
            .jump_duration => self.jump_duration = std.math.clamp(value, 0.3, 1.5),
            .camera_follow => self.camera_follow = std.math.clamp(value, 0.0, 1.0),
        }
    }
    pub fn rows(self: Settings) usize {
        return @intFromFloat(self.active_objects / 2);
    }
    pub fn bankRadians(self: Settings) f32 {
        return self.bank_degrees * std.math.pi / 180;
    }
};
pub const defaults: Settings = .{};

test "clamp settings and reject nonfinite inputs" {
    var s: Settings = .{};
    s.set(.field_width, 100);
    try std.testing.expectEqual(@as(f32, 12), s.field_width);
    s.set(.active_objects, 19);
    try std.testing.expectEqual(@as(usize, 10), s.rows());
    s.set(.downhill_speed, std.math.nan(f32));
    try std.testing.expectEqual(defaults.downhill_speed, s.downhill_speed);
    try std.testing.expectApproxEqAbs(@as(f32, 0.30), defaults.bankRadians(), 0.00001);
}

test "tuning IDs decode safely across Zig versions" {
    for ([_]Key{ .tree_scale, .stump_scale, .boulder_scale, .bank_degrees, .field_width, .steering_speed, .downhill_speed, .active_objects, .jump_duration, .camera_follow }, 0..) |expected, i| {
        try std.testing.expectEqual(expected, Key.fromId(@intCast(i)).?);
        try std.testing.expectEqual(@as(u32, @intCast(i)), @intFromEnum(expected));
    }
    try std.testing.expect(Key.fromId(10) == null);
    try std.testing.expect(Key.fromId(0xffffffff) == null);
}
