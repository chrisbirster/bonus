const std = @import("std");
pub const Kind = enum { tree, small_tree, ice, stump, ramp };

pub fn radius(kind: Kind) f32 {
    return switch (kind) {
        .tree => 0.23, .small_tree => 0.16, .ice => 0.19, .stump => 0.10, .ramp => 0.23,
    };
}

pub fn isLow(kind: Kind) bool {
    return kind == .ice or kind == .stump;
}

pub fn obstacleHeight(kind: Kind, boulder_scale: f32, stump_scale: f32) f32 {
    return switch (kind) {
        .ice => 0.265 * boulder_scale,
        .stump => 0.283 * stump_scale,
        else => 0,
    };
}

pub fn elevation(remaining: f32, duration: f32, ramp_jump: bool, ramp_height: f32) f32 {
    if (remaining <= 0 or duration <= 0) return 0;
    const p = std.math.clamp(1 - remaining / duration, 0, 1);
    const peak: f32 = if (ramp_jump) 120.0 / 145.0 else 85.0 / 145.0;
    return 4 * p * (1 - p) * peak + if (ramp_jump) ramp_height * (1 - p) else 0;
}

// Preserve a small arcade takeoff allowance, not blanket airborne immunity.
pub fn clearsLow(height: f32, remaining: f32, duration: f32, ramp_jump: bool, ramp_height: f32) bool {
    if (remaining <= 0) return false;
    if (!ramp_jump and duration - remaining <= 0.075) return true;
    return elevation(remaining, duration, ramp_jump, ramp_height) + 0.025 >= height;
}

test "low objects require clearance except during short takeoff grace" {
    try std.testing.expect(clearsLow(0.464, 0.35, 0.70, false, 0));
    try std.testing.expect(clearsLow(0.464, 0.69, 0.70, false, 0));
    try std.testing.expect(!clearsLow(0.464, 0.02, 0.70, false, 0));
    try std.testing.expect(!clearsLow(0.464, 0, 0.70, false, 0));
}
