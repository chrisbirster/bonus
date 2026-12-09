const std = @import("std");
const tricks = @import("../tricks.zig");

// Time is in seconds; elevation is in world units. The existing base
// trajectory stays compatible with collision clearance and the F2 jump slider.
pub const early_selection: f32 = 0.12;
pub const Flight = struct { remaining: f32, duration: f32 };

pub fn selectMove(flight: Flight, sequence: tricks.Sequence, kind: tricks.Trick) Flight {
    const elapsed = @max(0, flight.duration - flight.remaining);
    if (elapsed > early_selection or (sequence.active != null and !sequence.automatic)) return flight;
    const needed = tricks.duration(kind) + sequence.delay + tricks.settle_time;
    const extra = @max(0, needed - flight.remaining);
    return .{ .remaining = flight.remaining + extra, .duration = flight.duration + extra };
}

pub fn elevation(remaining: f32, duration: f32, ramp_jump: bool, ramp_height: f32) f32 {
    if (remaining <= 0 or duration <= 0) return 0;
    const p = std.math.clamp(1 - remaining / duration, 0, 1);
    // Long sequences receive a slightly higher apex, bounded to preserve framing.
    const base: f32 = if (ramp_jump) 120.0 / 145.0 else 85.0 / 145.0;
    const peak = base * std.math.clamp(duration / (if (ramp_jump) @as(f32, 0.85) else @as(f32, 0.70)), 1, 1.30);
    return 4 * p * (1 - p) * peak + if (ramp_jump) ramp_height * (1 - p) else 0;
}

test "long moves get enough airtime from either launch, not from late input" {
    for ([_]bool{ false, true }) |ramp_jump| {
        const initial: f32 = if (ramp_jump) 0.85 else 0.7;
        const seq = tricks.Sequence.begin(ramp_jump);
        const selected = selectMove(.{ .remaining = initial, .duration = initial }, seq, .double_flip_grab);
        try std.testing.expectApproxEqAbs(@as(f32, 1.41), selected.duration, 0.0001);
        const late = selectMove(.{ .remaining = 0.2, .duration = initial }, seq, .double_flip_grab);
        try std.testing.expectEqual(initial, late.duration);
    }
}
test "flight starts and ends at the correct height" {
    try std.testing.expectEqual(@as(f32, 0), elevation(0.7, 0.7, false, 0.35));
    try std.testing.expectApproxEqAbs(@as(f32, 0.35), elevation(0.85, 0.85, true, 0.35), 0.00001);
    try std.testing.expectEqual(@as(f32, 0), elevation(0, 1.41, true, 0.35));
}
