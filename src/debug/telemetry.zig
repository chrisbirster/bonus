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
        15 => blk: {
            var nearest: ?game.Object = null;
            for (state.activeObjects()) |o| {
                if (o.enabled and o.z >= 0 and (nearest == null or o.z < nearest.?.z)) nearest = o;
            }
            const o = nearest orelse break :blk -1;
            const p = cam.project(.{ .x = o.x, .y = 0, .z = o.z }) orelse break :blk -1;
            const w: f32 = switch (o.kind) {
                .tree => 2.1275 * state.settings.tree_scale,
                .small_tree => 1.0925 * state.settings.tree_scale,
                .ice => state.settings.boulder_scale,
                .stump => 0.52 * state.settings.stump_scale,
                .ramp => 1.058,
            };
            break :blk w * p.pixels_per_unit;
        },
        16 => floor.x + (board.x - floor.x) * @cos(state.bank) - (board.y - floor.y) * @sin(state.bank),
        17 => floor.y + (board.x - floor.x) * @sin(state.bank) + (board.y - floor.y) * @cos(state.bank),
        else => 0,
    };
}

// Isolated fixtures never modify the normal game's startup or course.
// Disabled slots remain far away from the recycling boundary.
pub fn setup(state: *game.Game, scenario: u32) bool {
    if (scenario > 5) return false;
    state.* = .{};
    if (scenario == 0) return true;
    for (&state.objects) |*o| o.* = .{ .kind = .tree, .x = 0, .z = 100, .enabled = false };
    if (scenario == 5) {
        // Isolated forest camera fixture: safe flanks and a level-nine HUD.
        state.progress.number = 9;
        state.progress.banner_time = 0;
        state.score = 385670;
        for (0..state.settings.rows()) |i| {
            const z = 12 + @as(f32, @floatFromInt(i)) * 14;
            state.objects[i * 2] = .{ .kind = .tree, .x = -3.1, .z = z };
            state.objects[i * 2 + 1] = .{ .kind = .small_tree, .x = 3.1, .z = z + 4 };
        }
        return true;
    }
    if (scenario != 1) {
        const kind: game.Kind = switch (scenario) { 2 => .ice, 3 => .ramp, else => .tree };
        state.objects[0] = .{ .kind = kind, .x = 0, .z = 9 };
    }
    return true;
}
