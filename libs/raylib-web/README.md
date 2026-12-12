# Raylib for Zig and WebAssembly

This package exposes the Raylib functions in [src/root.zig](src/root.zig). Desktop code calls system Raylib through its C header. On wasm32 the Zig adapter passes pointers to [runtime/raylib.js](runtime/raylib.js), which implements the subset with Canvas 2D and keyboard events. The package has no dependency on Bonus.

## Run the standalone demo

From this folder, build with Zig 0.16.0 or 0.14.1 and serve the resulting static files with an HTTP server.

```sh
zig build
python3 -m http.server 6969 --bind 127.0.0.1 --directory zig-out/web
```

Open [localhost:6969](http://localhost:6969) and move the square with the arrow keys. [examples/square.zig](examples/square.zig) and [examples/index.html](examples/index.html) form the complete example.

## Use in another project

Copy this package directory into your project under `libs/raylib-web`. Add the following entry to the dependencies in your project's `build.zig.zon`.

```zig
.raylib_web = .{ .path = "libs/raylib-web" },
```

A minimal browser build in `build.zig` uses the package's web target and executable helper.

```zig
const std = @import("std");
const raylib = @import("raylib_web");

pub fn build(b: *std.Build) void {
    const dep = b.dependency("raylib_web", .{
        .target = raylib.webTarget(b),
        .optimize = .ReleaseSmall,
    });
    const app = raylib.webExecutable(b, "game", b.path("src/root.zig"), dep.module("raylib"));
    const install = b.getInstallStep();
    install.dependOn(&b.addInstallFile(app.getEmittedBin(), "web/game.wasm").step);
    install.dependOn(&b.addInstallFile(dep.path("runtime/raylib.js"), "web/raylib.js").step);
    b.installFile("index.html", "web/index.html");
}
```

Use `const rl = @import("raylib");` in the game. Export `InitGame`, `GameFrame` and `CloseGame` as shown in the square example. Point the HTML launcher's `wasmUrl` at `./game.wasm`. The browser schedules one frame per animation callback. An ordinary blocking desktop loop would prevent the browser from processing events.

For native builds, pass the desktop target and optimization mode to `b.dependency` and call `app.root_module.addImport("raylib", dep.module("raylib"))` on your desktop executable. Install Raylib and pkg-config first. Call the same lifecycle functions from the desktop loop while `!rl.WindowShouldClose()`.

## Scope

Register textures before initialization with `runRaylib(canvas, { wasmUrl, textures: [{ path, url }] })`. The path must match the string passed to `rl.LoadTexture`. The runtime supports point filtering and white texture tint with alpha. The web ABI handles this package's pointer layout and cannot load arbitrary precompiled Raylib binaries. Use the returned launcher's `stop()` to release input bindings and close the game.
