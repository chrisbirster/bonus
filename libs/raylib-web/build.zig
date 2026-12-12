const std = @import("std");
const Build = std.Build;

pub fn build(b: *Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const rl = b.addModule("raylib", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    if (target.result.cpu.arch != .wasm32) {
        rl.link_libc = true;
        rl.linkSystemLibrary("raylib", .{ .use_pkg_config = .force });
    }

    // A standalone build exercises the package without any game dependencies.
    const wasm = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = webTarget(b),
        .optimize = .ReleaseSmall,
    });
    const demo = webExecutable(b, "raylib-demo", b.path("examples/square.zig"), wasm);
    b.installFile("examples/index.html", "web/index.html");
    b.installFile("runtime/raylib.js", "web/raylib.js");
    b.getInstallStep().dependOn(&b.addInstallFile(demo.getEmittedBin(), "web/raylib-demo.wasm").step);
}

pub fn webTarget(b: *Build) Build.ResolvedTarget {
    return b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .freestanding });
}

// The JS host drives InitGame/GameFrame/CloseGame via requestAnimationFrame.
pub fn webExecutable(b: *Build, name: []const u8, source: Build.LazyPath, rl: *Build.Module) *Build.Step.Compile {
    const app = b.createModule(.{
        .root_source_file = source,
        .target = webTarget(b),
        .optimize = .ReleaseSmall,
    });
    app.addImport("raylib", rl);
    const exe = b.addExecutable(.{ .name = name, .root_module = app });
    exe.entry = .disabled;
    exe.rdynamic = true;
    return exe;
}
