const game = @import("../game.zig");
const camera = @import("../camera.zig");

// Stable numeric field IDs; read-only metrics for the isolated replay player.
pub fn read(state: *const game.Game, id: u32) f32 {
    const cam: camera.Camera = .{ .x = state.camera_x };
    const floor = cam.project(.{ .x = state.x, .y = 0, .z = 0 }).?;
    const board = cam.project(.{ .x = state.x, .y = state.riderElevation(), .z = 0 }).?;
    return switch (id) {
        0 => state.x, 1 => state.steer, 2 => state.bank,
        3 => state.air, 4 => state.airtime, 5 => state.riderElevation(),
        6 => floor.y - board.y, 7 => state.distance,
        8 => @floatFromInt(@intFromEnum(state.animation_state.phase(state.air, state.sequence, state.crashed))),
        9 => @floatFromInt(state.animation_state.pose(state.air, state.sequence, state.steer, state.crashed, state.crash_time).id),
        10 => @floatFromInt(state.last_points),
        11 => @floatFromInt(state.progress.number),
        12 => board.x, 13 => board.y,
        14 => blk: {
            var nearest: f32 = -1;
            for (state.activeObjects()) |o| {
                if (o.enabled and o.z >= 0 and (nearest < 0 or o.z < nearest)) nearest = o.z;
            }
            break :blk nearest;
        },
        else => 0,
    };
}

// Isolated fixtures never modify the normal game's startup or course.
// Disabled slots remain far away from the recycling boundary.
pub fn setup(state: *game.Game, scenario: u32) bool {
    if (scenario > 4) return false;
    state.* = .{};
    if (scenario == 0) return true;
    for (&state.objects) |*o| o.* = .{ .kind = .tree, .x = 0, .z = 100, .enabled = false };
    if (scenario != 1) {
        const kind: game.Kind = switch (scenario) { 2 => .ice, 3 => .ramp, else => .tree };
        state.objects[0] = .{ .kind = kind, .x = 0, .z = 9 };
    }
    return true;
}
