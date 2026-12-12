const game = @import("main.zig");
const rl = @import("raylib.zig");
pub fn run(frame_limit:?usize) !void {
    if(game.InitGame()==0)return error.AtlasLoadFailed;
    defer game.CloseGame();
    if(frame_limit!=null)_=game.toggle_debug();
    var frames:usize=0;
    while(!rl.WindowShouldClose()){
        game.GameFrame();
        frames+=1;
        if(frame_limit)|limit|{if(frames>=limit)break;}
    }
}
pub fn main() !void { try run(null); }
