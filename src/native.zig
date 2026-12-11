const game = @import("main.zig");
const backend = @import("render/raylib_backend.zig");
const rl = backend.rl;
const tricks = @import("tricks.zig");
pub fn run(frame_limit: ?usize) !void {
    rl.InitWindow(800,600,"Bonus - Zig + Raylib");
    defer rl.CloseWindow();
    if(!backend.load())return error.AtlasLoadFailed;
    defer backend.unload();
    rl.SetTargetFPS(60);
    game.init();
    if(frame_limit!=null)_=game.toggle_debug();
    var accumulator:f32=0;
    var edges:u32=0;
    var frames:usize=0;
    const step:f32=1.0/120.0;
    while(!rl.WindowShouldClose()){
        var held:u32=0;
        if(rl.IsKeyDown(rl.KEY_LEFT) or rl.IsKeyDown(rl.KEY_A))held|=1;
        if(rl.IsKeyDown(rl.KEY_RIGHT) or rl.IsKeyDown(rl.KEY_D))held|=2;
        if(rl.IsKeyPressed(rl.KEY_SPACE))edges|=8|tricks.direction_captured|(held<<10);
        if(rl.IsKeyPressed(rl.KEY_R))edges|=4;
        if(rl.IsKeyPressed(rl.KEY_P))edges|=16;
        if(rl.IsKeyPressed(rl.KEY_F3))_=game.toggle_debug();
        accumulator+=@min(rl.GetFrameTime(),0.05);
        while(accumulator>=step){
            game.update(step,held|edges);
            edges=0;accumulator-=step;
        }
        rl.BeginDrawing();
        rl.ClearBackground(.{.r=245,.g=245,.b=245,.a=255});
        game.render();
        rl.EndDrawing();
        frames+=1;
        if(frame_limit)|limit|{if(frames>=limit)break;}
    }
}
pub fn main() !void { try run(null); }
