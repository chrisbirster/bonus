const std = @import("std");
const collision = @import("collision.zig");
pub const Object = struct { kind: collision.Kind, x: f32, z: f32, enabled: bool = true };

// Stateless seeded variation. No allocations and no per-frame randomness.
fn hash(seed: u32) u32 {
    var v = seed +% 0x9e3779b9;
    v = (v ^ (v >> 16)) *% 0x85ebca6b;
    v = (v ^ (v >> 13)) *% 0xc2b2ae35;
    return v ^ (v >> 16);
}
fn unit(v: u32) f32 {
    return @as(f32, @floatFromInt(v & 0xffff)) / 65535;
}

pub const Profile = struct { ramp_period: u32, second_chance: u32, forest: bool = false };
pub fn profile(level: u32) Profile {
    return switch (level) {
        1, 2 => .{ .ramp_period = 4, .second_chance = 5 },
        3, 4 => .{ .ramp_period = 5, .second_chance = 6 },
        5, 6 => .{ .ramp_period = 4, .second_chance = 7 },
        7, 8 => .{ .ramp_period = 3, .second_chance = 7 },
        9 => .{ .ramp_period = 0, .second_chance = 10, .forest = true },
        else => .{ .ramp_period = 3, .second_chance = 4 },
    };
}
pub fn vary(pair: [2]Object, serial: u32, level: u32, half_width: f32, spacing: f32) [2]Object {
    var result = pair;
    const a = hash(serial +% (level *% 0x1a2b3c));
    const b = hash(a);
    const p = profile(level);
    // Level 9 is a sustained forest; level 10 opens back up to mixed terrain.
    if (p.forest) {
        result[0].kind = if (a % 3 == 0) .small_tree else .tree;
        result[0].x = (unit(a) * 2 - 1) * half_width * 0.95;
        result[1].kind = if (b % 3 == 0) .small_tree else .tree;
        result[1].x = (if (result[0].x < 0) @as(f32, 1) else -1) * half_width * (0.45 + unit(b) * 0.65);
        result[1].z = result[0].z + spacing * (0.32 + 0.22 * unit(b));
        return result;
    }
    if (serial % p.ramp_period == p.ramp_period - 2 or result[0].kind == .ramp) {
        result[0].kind = .ramp;
        result[0].x = (unit(a) * 2 - 1) * half_width * 0.65;
    } else {
        const kinds = [_]collision.Kind{ .tree, .small_tree, .ice, .stump };
        result[0].kind = kinds[(a >> 16) % kinds.len];
        result[0].x = (unit(a) * 2 - 1) * half_width * 1.30;
        result[0].enabled = a % 11 != 0;
    }
    const kinds = [_]collision.Kind{ .tree, .small_tree, .ice, .stump };
    result[1].kind = kinds[(b >> 16) % kinds.len];
    const flank: f32 = if (result[0].x < 0) 1 else -1;
    result[1].x = flank * half_width * (0.55 + unit(b) * 0.90);
    result[1].z = result[0].z + spacing * (0.16 + 0.20 * unit(hash(b)));
    // Later levels fill more of the existing bounded slots, not more slots.
    result[1].enabled = b % 10 < p.second_chance;
    return result;
}

test "seeded course keeps ramps reachable and scenery separated" {
    const pair = [_]Object{ .{ .kind = .tree, .x = 0, .z = 20 }, .{ .kind = .ice, .x = 0, .z = 22 } };
    for (8..100) |i| {
        const serial: u32 = @intCast(i);
        const a = vary(pair, serial, 1, 2.2, 14);
        const b = vary(pair, serial, 1, 2.2, 14);
        try std.testing.expectEqualDeep(a, b);
        try std.testing.expect(a[1].z > a[0].z and a[1].z < a[0].z + 14);
        if (a[0].kind == .ramp) try std.testing.expect(a[0].enabled and @abs(a[0].x) < 2.2);
        try std.testing.expect(a[0].x * a[1].x <= 0);
    }
}

test "forest contains only trees and endless course restores ramps" {
    const base = [_]Object{ .{ .kind = .ramp, .x = 0, .z = 20 }, .{ .kind = .ice, .x = 0, .z = 22 } };
    for (0..32) |i| {
        const forest = vary(base, @intCast(i), 9, 2.2, 14);
        for (forest) |o| try std.testing.expect(o.enabled and (o.kind == .tree or o.kind == .small_tree));
        const open = vary(base, @intCast(i), 10, 2.2, 14);
        try std.testing.expectEqual(collision.Kind.ramp, open[0].kind);
    }
}
