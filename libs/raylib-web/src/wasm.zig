pub const Color = extern struct { r: u8, g: u8, b: u8, a: u8 };
pub const Vector2 = extern struct { x: f32, y: f32 };
pub const Rectangle = extern struct { x: f32, y: f32, width: f32, height: f32 };
pub const Texture2D = extern struct { id: u32, width: c_int, height: c_int, mipmaps: c_int, format: c_int };
pub const WHITE: Color = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
pub const GREEN: Color = .{ .r = 0, .g = 228, .b = 48, .a = 255 };
pub const BLACK: Color = .{ .r = 0, .g = 0, .b = 0, .a = 255 };
pub const KEY_SPACE = 32;
pub const KEY_A = 65;
pub const KEY_D = 68;
pub const KEY_R = 82;
pub const KEY_P = 80;
pub const KEY_UP = 265;
pub const KEY_DOWN = 264;
pub const KEY_RIGHT = 262;
pub const KEY_LEFT = 263;
pub const KEY_F3 = 292;
pub const TEXTURE_FILTER_POINT = 0;
const abi = struct {
    pub extern "env" fn InitWindow(c_int, c_int, [*:0]const u8) void;
    pub extern "env" fn CloseWindow() void;
    pub extern "env" fn WindowShouldClose() bool;
    pub extern "env" fn SetTargetFPS(c_int) void;
    pub extern "env" fn GetFrameTime() f32;
    pub extern "env" fn IsKeyDown(c_int) bool;
    pub extern "env" fn IsKeyPressed(c_int) bool;
    pub extern "env" fn BeginDrawing() void;
    pub extern "env" fn EndDrawing() void;
    pub extern "env" fn BeginScissorMode(c_int, c_int, c_int, c_int) void;
    pub extern "env" fn EndScissorMode() void;
    pub extern "env" fn ClearBackground(*const Color) void;
    pub extern "env" fn DrawRectangle(c_int, c_int, c_int, c_int, *const Color) void;
    pub extern "env" fn DrawRectanglePro(*const Rectangle, *const Vector2, f32, *const Color) void;
    pub extern "env" fn DrawTriangle(*const Vector2, *const Vector2, *const Vector2, *const Color) void;
    pub extern "env" fn DrawLineEx(*const Vector2, *const Vector2, f32, *const Color) void;
    pub extern "env" fn DrawText([*:0]const u8, c_int, c_int, c_int, *const Color) void;
    pub extern "env" fn MeasureText([*:0]const u8, c_int) c_int;
    pub extern "env" fn LoadTexture(*Texture2D, [*:0]const u8) void;
    pub extern "env" fn UnloadTexture(*const Texture2D) void;
    pub extern "env" fn SetTextureFilter(*const Texture2D, c_int) void;
    pub extern "env" fn DrawTexturePro(*const Texture2D, *const Rectangle, *const Rectangle, *const Vector2, f32, *const Color) void;
};
pub const InitWindow = abi.InitWindow;
pub const CloseWindow = abi.CloseWindow;
pub const WindowShouldClose = abi.WindowShouldClose;
pub const SetTargetFPS = abi.SetTargetFPS;
pub const GetFrameTime = abi.GetFrameTime;
pub const IsKeyDown = abi.IsKeyDown;
pub const IsKeyPressed = abi.IsKeyPressed;
pub const BeginDrawing = abi.BeginDrawing;
pub const EndDrawing = abi.EndDrawing;
pub const BeginScissorMode = abi.BeginScissorMode;
pub const EndScissorMode = abi.EndScissorMode;
pub const MeasureText = abi.MeasureText;
pub fn ClearBackground(c: Color) void {
    abi.ClearBackground(&c);
}
pub fn DrawRectangle(x: c_int, y: c_int, w: c_int, h: c_int, c: Color) void {
    abi.DrawRectangle(x, y, w, h, &c);
}
pub fn DrawRectanglePro(r: Rectangle, o: Vector2, a: f32, c: Color) void {
    abi.DrawRectanglePro(&r, &o, a, &c);
}
pub fn DrawTriangle(a: Vector2, b: Vector2, c: Vector2, t: Color) void {
    abi.DrawTriangle(&a, &b, &c, &t);
}
pub fn DrawLineEx(a: Vector2, b: Vector2, w: f32, c: Color) void {
    abi.DrawLineEx(&a, &b, w, &c);
}
pub fn DrawText(s: [*:0]const u8, x: c_int, y: c_int, z: c_int, c: Color) void {
    abi.DrawText(s, x, y, z, &c);
}
pub fn LoadTexture(s: [*:0]const u8) Texture2D {
    var t: Texture2D = undefined;
    abi.LoadTexture(&t, s);
    return t;
}
pub fn UnloadTexture(t: Texture2D) void {
    abi.UnloadTexture(&t);
}
pub fn SetTextureFilter(t: Texture2D, f: c_int) void {
    abi.SetTextureFilter(&t, f);
}
pub fn DrawTexturePro(t: Texture2D, s: Rectangle, d: Rectangle, o: Vector2, a: f32, c: Color) void {
    abi.DrawTexturePro(&t, &s, &d, &o, a, &c);
}
