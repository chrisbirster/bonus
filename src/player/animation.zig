const std = @import("std");
const tricks = @import("../tricks.zig");

pub const Phase = enum { riding, takeoff, trick, airborne, landing, celebration, wipeout };
pub const Pose = struct {
    id: u32,
    scale: f32 = 1,
    width_factor: f32 = 1,
    // Rotate/flip around the body, not the bottom of an inverted frame.
    center_pivot: bool = false,
    lean: f32 = 0,
};
pub const source_widths = [_]f32{ 184, 183, 145, 149, 211, 201, 123, 128, 249, 281, 171, 225 };
pub const source_heights = [_]f32{ 227, 262, 214, 219, 139, 136, 136, 139, 171, 232, 267, 177 };

// Calibrated from visible red/blue raster bounds, not from invented skeletons.
fn groundPose(id: u32, lean: f32) Pose {
    const heights = [_]f32{ 0.78, 0.91, 0.75, 0.84 };
    const widths = [_]f32{ 1.40, 1.41, 1.33, 1.26 };
    return .{ .id = id, .scale = heights[id], .width_factor = widths[id], .lean = lean };
}

pub const Controller = struct {
    recovery: f32 = 0,
    celebrated: bool = false,

    pub fn begin(self: *Controller) void { self.* = .{}; }
    pub fn land(self: *Controller, scored: bool) void {
        self.recovery = if (scored) 0.35 else 0.10;
        self.celebrated = scored;
    }
    pub fn advance(self: *Controller, dt: f32) void {
        self.recovery = @max(0, self.recovery - dt);
    }
    pub fn phase(self: Controller, air: f32, sequence: tricks.Sequence, crashed: bool) Phase {
        if (crashed) return .wipeout;
        if (air > 0) {
            if (sequence.delay > 0) return .takeoff;
            if (sequence.active != null) return .trick;
            return .airborne;
        }
        if (self.recovery > 0) {
            if (self.celebrated and self.recovery < 0.325) return .celebration;
            return .landing;
        }
        return .riding;
    }
    pub fn pose(self: Controller, air: f32, sequence: tricks.Sequence, steer: f32, crashed: bool, crash_time: f32) Pose {
        const ride: u32 = if (steer < -0.22) 2 else if (steer > 0.92) 3 else if (steer > 0.22) 0 else 1;
        return switch (self.phase(air, sequence, crashed)) {
            .riding => groundPose(ride, steer * 0.06),
            .takeoff, .airborne, .landing => .{ .id = 4, .scale = 139.0 / 262.0 * 1.20 },
            .celebration => groundPose(1, 0),
            .wipeout => groundPose(ride, crash_time * 3.2),
            .trick => blk: {
                const id = sequence.pose() orelse 4;
                // Spin poses preserve their source aspect ratio. Flips use
                // individual screen-space body pivots in drawRider.
                break :blk .{ .id = id, .scale = source_heights[id] / 262 * 1.20, .center_pivot = id >= 8 };
            },
        };
    }
};

test "takeoff, trick, landing and celebration form explicit lifecycle" {
    var a: Controller = .{};
    var seq = tricks.Sequence.begin(true);
    try std.testing.expectEqual(Phase.takeoff, a.phase(0.85, seq, false));
    seq.advance(0.2);
    try std.testing.expectEqual(Phase.trick, a.phase(0.65, seq, false));
    a.land(true);
    try std.testing.expectEqual(Phase.landing, a.phase(0, seq, false));
    a.advance(0.10);
    try std.testing.expectEqual(Phase.celebration, a.phase(0, seq, false));
    try std.testing.expectEqual(@as(u32, 1), a.pose(0, seq, -1, false, 0).id);
    a.advance(0.4);
    try std.testing.expectEqual(Phase.riding, a.phase(0, seq, false));
}
