const game = @import("bonus");
const rl = @import("raylib");
pub fn run(frame_limit: ?usize) !void {
    // zig build run uses the repository root. Installed binaries also work
    // when launched from outside the project with assets beside the executable.
    if (!rl.FileExists("assets/spritesheet.png")) {
        if (!rl.ChangeDirectory(rl.GetApplicationDirectory())) return error.AssetDirectoryUnavailable;
    }
    if (game.InitGame() == 0) return error.AtlasLoadFailed;
    defer game.CloseGame();
    if (frame_limit != null) _ = game.toggle_debug();
    var frames: usize = 0;
    while (!rl.WindowShouldClose()) {
        game.GameFrame();
        frames += 1;
        if (frame_limit) |limit| {
            if (frames >= limit) break;
        }
    }
}
pub fn main() !void {
    try run(null);
}
