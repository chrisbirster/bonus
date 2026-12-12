const std = @import("std");
const raylib = @import("raylib_web");
const Build = std.Build;

pub fn build(b: *Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Native and web share src/root.zig but use different Raylib backends.
    const desktop = b.dependency("raylib_web", .{ .target = target, .optimize = optimize });
    const rl = desktop.module("raylib");
    const game = b.addModule("bonus", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    game.addImport("raylib", rl);
    const exe = nativeExecutable(b, "bonus", "src/main.zig", game, rl);
    b.installArtifact(exe);
    b.installDirectory(.{
        .source_dir = b.path("assets"),
        .install_dir = .bin,
        .install_subdir = "assets",
    });
    const run = b.addRunArtifact(exe);
    run.setCwd(b.path("."));
    b.step("run", "Play Bonus with desktop Raylib").dependOn(&run.step);

    const smoke = nativeExecutable(b, "bonus-native-smoke", "src/native_smoke.zig", game, rl);
    const smoke_run = b.addRunArtifact(smoke);
    smoke_run.setCwd(b.path("."));
    b.step("test-native", "Render six frames in a Raylib window").dependOn(&smoke_run.step);

    const browser = b.dependency("raylib_web", .{ .target = raylib.webTarget(b), .optimize = .ReleaseSmall });
    const wasm = browser.module("raylib");
    const game_wasm = raylib.webExecutable(b, "game", b.path("src/root.zig"), wasm);
    const square = raylib.webExecutable(b, "raylib-demo", browser.path("examples/square.zig"), wasm);
    const demo = b.step("demo", "Build the independent Raylib demo and runtime");
    demo.dependOn(&b.addInstallFile(square.getEmittedBin(), "web/raylib-demo.wasm").step);
    demo.dependOn(&b.addInstallFile(browser.path("runtime/raylib.js"), "web/raylib.js").step);
    demo.dependOn(&b.addInstallFile(browser.path("examples/index.html"), "web/raylib-demo.html").step);

    const web = b.step("web", "Build the static browser game and labs in zig-out/web");
    web.dependOn(demo);
    web.dependOn(&b.addInstallFile(game_wasm.getEmittedBin(), "web/game.wasm").step);
    web.dependOn(&b.addInstallDirectory(.{
        .source_dir = b.path("web"),
        .install_dir = .prefix,
        .install_subdir = "web",
        .include_extensions = &.{ ".html", ".js", ".json" },
    }).step);
    web.dependOn(&b.addInstallDirectory(.{
        .source_dir = b.path("assets"),
        .install_dir = .prefix,
        .install_subdir = "web/assets",
    }).step);

    const serve = b.addSystemCommand(&.{ "node", "scripts/serve.mjs" });
    serve.addArg(b.getInstallPath(.prefix, "web"));
    serve.step.dependOn(web);
    b.step("serve", "Build and serve the game on localhost:6969").dependOn(&serve.step);

    const all = b.step("all", "Build desktop and browser games");
    all.dependOn(b.getInstallStep());
    all.dependOn(web);

    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/game.zig"),
        .target = b.graph.host,
        .optimize = optimize,
    }) });
    b.step("test", "Run gameplay unit tests without desktop libraries").dependOn(&b.addRunArtifact(tests).step);
}

fn nativeExecutable(b: *Build, name: []const u8, source: []const u8, game: *Build.Module, rl: *Build.Module) *Build.Step.Compile {
    const main = b.createModule(.{
        .root_source_file = b.path(source),
        .target = game.resolved_target.?,
        .optimize = game.optimize.?,
    });
    main.addImport("bonus", game);
    main.addImport("raylib", rl);
    return b.addExecutable(.{ .name = name, .root_module = main });
}
