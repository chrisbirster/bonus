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

pub fn vary(pair: [2]Object, serial: u32, level: u32, half_width: f32, spacing: f32) [2]Object {
    var result = pair;
    const a = hash(serial +% (level *% 0x1a2b3c));
    const b = hash(a);
    // Reserve ramps at regular intervals and vary their reachable lateral placement.
    if (serial % 4 == 2 or result[0].kind == .ramp) {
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
    result[1].enabled = b % 10 < @min(9, 4 + level);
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
