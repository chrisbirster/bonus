const std = @import("std");

// x is the existing lateral track coordinate, y and z are world units.
// z=0 is the rider; positive z is downhill. The camera sits behind the rider.
pub const Vec3 = struct { x: f32, y: f32, z: f32 };
pub const Point = struct { x: f32, y: f32, depth: f32, pixels_per_unit: f32 };
pub const Config = struct {
    follow_distance: f32 = 2.6,
    eye_height: f32 = 1.55,
    vertical_fov_degrees: f32 = 69,
    pitch_degrees: f32 = 5,
    center_x: f32 = 400,
    center_y: f32 = 360,
    viewport_height: f32 = 600,
    lateral_units: f32 = 2.3,
    near: f32 = 0.20,
};
pub const defaults: Config = .{};

pub const Camera = struct {
    config: Config = defaults,
    x: f32 = 0,

    // The original rider is slightly right of the vanishing point.
    // Shift the camera, not just the sprite, so obstacles stay aligned.
    pub fn following(track_x: f32) Camera {
        return .{ .x = track_x - 0.218 };
    }

    fn pitch(self: Camera) f32 {
        return self.config.pitch_degrees * std.math.pi / 180;
    }
    pub fn focal(self: Camera) f32 {
        const a = self.config.vertical_fov_degrees * std.math.pi / 360;
        return self.config.viewport_height * 0.5 * @cos(a) / @sin(a);
    }
    pub fn horizon(self: Camera) f32 {
        const a = self.pitch();
        return self.config.center_y - self.focal() * @sin(a) / @cos(a);
    }
    pub fn toView(self: Camera, p: Vec3) Vec3 {
        const a = self.pitch();
        const dy = p.y - self.config.eye_height;
        const dz = p.z + self.config.follow_distance;
        return .{
            .x = (p.x - self.x) * self.config.lateral_units,
            .y = dy * @cos(a) + dz * @sin(a),
            .z = dz * @cos(a) - dy * @sin(a),
        };
    }
    pub fn projectView(self: Camera, p: Vec3) Point {
        const k = self.focal() / @max(p.z, self.config.near);
        return .{ .x = self.config.center_x + p.x * k,
            .y = self.config.center_y - p.y * k, .depth = p.z, .pixels_per_unit = k };
    }
    pub fn project(self: Camera, p: Vec3) ?Point {
        const view = self.toView(p);
        if (view.z < self.config.near) return null;
        return self.projectView(view);
    }
};

// Sutherland-Hodgman clipping against the camera near plane. A convex
// quad can grow to at most five vertices, so eight slots suffice.
pub const Polygon = struct { points: [8]Vec3 = undefined, len: usize = 0 };
pub fn clipNear(input: []const Vec3, near: f32) Polygon {
    var out: Polygon = .{};
    if (input.len == 0) return out;
    var previous = input[input.len - 1];
    for (input) |current| {
        const a = previous.z >= near;
        const b = current.z >= near;
        if (a != b) {
            const t = (near - previous.z) / (current.z - previous.z);
            out.points[out.len] = .{
                .x = previous.x + (current.x - previous.x) * t,
                .y = previous.y + (current.y - previous.y) * t,
                .z = near,
            };
            out.len += 1;
        }
        if (b) {
            out.points[out.len] = current;
            out.len += 1;
        }
        previous = current;
    }
    return out;
}

test "default chase camera anchors board low and sees horizon" {
    const cam: Camera = .{};
    const board = cam.project(.{ .x = 0, .y = 0, .z = 0 }).?;
    try std.testing.expectApproxEqAbs(@as(f32, 400), board.x, 0.01);
    try std.testing.expect(board.y > 565 and board.y < 574);
    try std.testing.expect(cam.horizon() > 320 and cam.horizon() < 335);
    const head = cam.project(.{ .x = 0, .y = 1.5, .z = 0 }).?;
    try std.testing.expect(board.y - head.y > 200);
}
test "depth scale, lateral symmetry and clipping" {
    const cam: Camera = .{};
    const near = cam.project(.{ .x = 0, .y = 0, .z = 0 }).?;
    const far = cam.project(.{ .x = 0, .y = 0, .z = 25 }).?;
    try std.testing.expect(near.y > far.y and near.pixels_per_unit > far.pixels_per_unit);
    const a = cam.project(.{ .x = -0.5, .y = 0, .z = 4 }).?;
    const b = cam.project(.{ .x = 0.5, .y = 0, .z = 4 }).?;
    try std.testing.expectApproxEqAbs(@as(f32, 800), a.x + b.x, 0.001);
    try std.testing.expect(cam.project(.{ .x = 0, .y = 0, .z = -5 }) == null);
    const polygon = clipNear(&.{
        .{ .x = -1, .y = 0, .z = -1 }, .{ .x = 1, .y = 0, .z = -1 },
        .{ .x = 1, .y = 0, .z = 1 }, .{ .x = -1, .y = 0, .z = 1 },
    }, 0.2);
    try std.testing.expectEqual(@as(usize, 4), polygon.len);
    for (polygon.points[0..polygon.len]) |p| try std.testing.expect(p.z >= 0.2);
}
