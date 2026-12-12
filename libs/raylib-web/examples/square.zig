const rl = @import("raylib");
var x: c_int = 60;
pub export fn InitGame() void {
    rl.InitWindow(400, 240, "Raylib Zig WASM demo");
    rl.SetTargetFPS(60);
}
pub export fn GameFrame() void {
    if (rl.IsKeyDown(rl.KEY_RIGHT)) x += 2;
    if (rl.IsKeyDown(rl.KEY_LEFT)) x -= 2;
    rl.BeginDrawing();
    rl.ClearBackground(rl.WHITE);
    rl.DrawRectangle(x, 100, 48, 48, rl.GREEN);
    rl.DrawText("Arrow keys move the square", 12, 16, 18, rl.BLACK);
    rl.EndDrawing();
}
pub export fn CloseGame() void {
    rl.CloseWindow();
}
