const std = @import("std");
pub const Kind = enum { tree, small_tree, ice, stump, ramp };

pub fn radius(kind: Kind) f32 {
    return switch (kind) {
        .tree => 0.23, .small_tree => 0.16, .ice => 0.19, .stump => 0.10, .ramp => 0.23,
    };
}

pub fn depthRadius(kind: Kind) f32 {
    return switch (kind) {
        .tree => 0.23, .small_tree => 0.16, .ice => 0.32, .stump => 0.17, .ramp => 0,
    };
}

const Interval = struct { lo: f32, hi: f32 };
fn slab(start: f32, end: f32, radius_value: f32) ?Interval {
    const delta = end - start;
    if (@abs(delta) < 0.000001) {
        if (@abs(start) > radius_value) return null;
        return .{ .lo = 0, .hi = 1 };
    }
    const a = (-radius_value - start) / delta;
    const b = (radius_value - start) / delta;
    const lo = @max(0, @min(a, b));
    const hi = @min(1, @max(a, b));
    if (lo > hi) return null;
    return .{ .lo = lo, .hi = hi };
}

// Relative swept rectangle overlap in track-x/downhill-z, including lateral
// entry within a frame. Low obstacles sample clearance near the center of the overlap.
pub fn overlap(kind: Kind, old_x: f32, new_x: f32, old_z: f32, new_z: f32) ?f32 {
    const x = slab(old_x, new_x, radius(kind)) orelse return null;
    const z = slab(old_z, new_z, depthRadius(kind)) orelse return null;
    const lo = @max(x.lo, z.lo);
    const hi = @min(x.hi, z.hi);
    if (lo > hi) return null;
    const center = if (old_z != new_z) old_z / (old_z - new_z) else lo;
    return std.math.clamp(center, lo, hi);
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

test "swept obstacle volume detects crossing and lateral entry" {
    try std.testing.expect(overlap(.tree, 0, 0, 1, -1) != null);
    try std.testing.expect(overlap(.tree, -0.5, 0, -0.1, -0.2) != null);
    try std.testing.expect(overlap(.tree, 1, 1, 1, -1) == null);
    try std.testing.expect(overlap(.tree, 0, 0, -1, -2) == null);
}
