const std = @import("std");
const camera = @import("../camera.zig");

pub const half_width: f32 = 0.23;
pub const length: f32 = 1.5;
pub const height: f32 = 0.35;

// Object z is the raised lip, not the center of the ramp. The entry is
// closer to the camera, at z-length; the rider launches when z crosses 0.
pub fn lift(rider_x: f32, ramp_x: f32, lip_z: f32) f32 {
    if (@abs(rider_x - ramp_x) >= half_width or lip_z < 0 or lip_z > length) return 0;
    return height * (1 - lip_z / length);
}
const draw_api = @import("api.zig");
const path_begin = draw_api.path_begin;
const path_point = draw_api.path_point;
const path_fill = draw_api.path_fill;

fn face(cam: camera.Camera, points: []const camera.Vec3, color: u32) void {
    var view: [4]camera.Vec3 = undefined;
    for (points, 0..) |p, i| view[i] = cam.toView(p);
    const clipped = camera.clipNear(view[0..points.len], cam.config.near);
    if (clipped.len < 3) return;
    const first = cam.projectView(clipped.points[0]);
    path_begin(first.x, first.y);
    for (clipped.points[1..clipped.len]) |p| {
        const q = cam.projectView(p);
        path_point(q.x, q.y);
    }
    path_fill(color);
}

fn top(x: f32, z: f32, lateral: f32, t: f32) camera.Vec3 {
    return .{ .x = x + lateral, .y = height * t, .z = z - length + length * t };
}

pub fn draw(cam: camera.Camera, x: f32, z: f32) void {
    const a = top(x, z, -half_width, 0);
    const b = top(x, z, half_width, 0);
    const c = top(x, z, half_width, 1);
    const d = top(x, z, -half_width, 1);
    const c_ground: camera.Vec3 = .{ .x = c.x, .y = 0, .z = z };
    const d_ground: camera.Vec3 = .{ .x = d.x, .y = 0, .z = z };
    // Only the side facing the camera is visible; at center the top is symmetric.
    if (cam.x < x - half_width) face(cam, &.{ a, d, d_ground }, 0x91cbe9);
    if (cam.x > x + half_width) face(cam, &.{ b, c_ground, c }, 0x91cbe9);
    if (z < -cam.config.follow_distance) face(cam, &.{ d, c, c_ground, d_ground }, 0x91cbe9);
    face(cam, &.{ a, b, c, d }, 0xc7e4f5);
    const border: f32 = 0.035;
    face(cam, &.{ a, top(x,z,-half_width+border,0), top(x,z,-half_width+border,1), d }, 0xdf6b80);
    face(cam, &.{ top(x,z,half_width-border,0), b, c, top(x,z,half_width-border,1) }, 0xdf6b80);
    face(cam, &.{ top(x,z,-half_width,0.91), top(x,z,half_width,0.91), c, d }, 0xdf6b80);
}

test "ramp lift reaches lip and respects width" {
    try std.testing.expectEqual(@as(f32, 0), lift(0,0,length));
    try std.testing.expectApproxEqAbs(height * 0.5, lift(0,0,length * 0.5), 0.0001);
    try std.testing.expectApproxEqAbs(height, lift(0,0,0), 0.0001);
    try std.testing.expectEqual(@as(f32, 0), lift(half_width+0.01,0,0));
    try std.testing.expectEqual(@as(f32, 0), lift(0,0,-0.01));
}
