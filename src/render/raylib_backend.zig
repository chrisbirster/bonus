const std = @import("std");
const atlas = @import("atlas.zig");
pub const rl = @import("../raylib.zig");

var texture: rl.Texture2D = .{.id=0,.width=1024,.height=898,.mipmaps=1,.format=7};
var bank: f32 = 0;
var pivot: rl.Vector2 = .{ .x = 0, .y = 0 };
var debug_enabled = false;
var best: u32 = 0;
pub fn setBest(value:u32) void { best=value; }
const Bounds = struct { anchor: rl.Vector2, origin: rl.Vector2, w: f32, h: f32, angle: f32 };
var bounds: [64]Bounds = undefined;
var bounds_len: usize = 0;
var path: [64]rl.Vector2 = undefined;
var path_len: usize = 0;
const white: rl.Color = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
const green: rl.Color = .{ .r = 0, .g = 232, .b = 60, .a = 255 };
fn color(rgb: u32) rl.Color {
    return .{ .r = @truncate(rgb >> 16), .g = @truncate(rgb >> 8), .b = @truncate(rgb), .a = 255 };
}
fn vec(x: f32, y: f32) rl.Vector2 { return .{ .x = x, .y = y }; }
fn rotate(p: rl.Vector2, angle: f32) rl.Vector2 {
    return vec(p.x*@cos(angle)-p.y*@sin(angle),p.x*@sin(angle)+p.y*@cos(angle));
}
fn transform(x: f32,y: f32) rl.Vector2 {
    const p = rotate(vec(x-pivot.x,y-pivot.y),bank);
    return vec(p.x+pivot.x,p.y+pivot.y);
}
fn degrees(angle: f32) f32 { return angle * (180.0 / std.math.pi); }
pub fn load() bool {
    texture = rl.LoadTexture("web/assets/spritesheet.png");
    if (texture.id == 0) return false;
    rl.SetTextureFilter(texture, rl.TEXTURE_FILTER_POINT);
    return true;
}
pub fn unload() void { if (texture.id != 0) rl.UnloadTexture(texture); }
pub fn debug_begin(enabled: u32) void { debug_enabled = enabled != 0; bounds_len = 0; }
pub fn world_begin(angle: f32,x: f32,y: f32) void {
    bank=angle; pivot=vec(x,y);
    rl.BeginScissorMode(0,58,800,516);
}
pub fn world_end() void { rl.EndScissorMode(); bank=0; pivot=vec(0,0); }
pub fn rect(x: f32,y: f32,w: f32,h: f32,rgb: u32) void {
    const p=transform(x,y);
    rl.DrawRectanglePro(.{ .x=p.x,.y=p.y,.width=w,.height=h },vec(0,0),degrees(bank),color(rgb));
}
pub fn path_begin(x: f32,y: f32) void { path_len=0;path_point(x,y); }
pub fn path_point(x: f32,y: f32) void {
    if (path_len < path.len) { path[path_len]=transform(x,y);path_len+=1; }
}
fn cross(a: rl.Vector2,b: rl.Vector2,c: rl.Vector2) f32 {
    return (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
}
fn triangle(a: rl.Vector2,b: rl.Vector2,c: rl.Vector2,tint: rl.Color) void {
    if (cross(a,b,c) < 0) rl.DrawTriangle(a,b,c,tint) else rl.DrawTriangle(a,c,b,tint);
}
pub fn path_fill(rgb: u32) void {
    if (path_len < 3) return;
    // Bounded ear clipping for concave mountains and convex ramp faces.
    var ids: [64]usize = undefined;
    var area: f32 = 0;
    for (0..path_len) |i| {
        ids[i]=i;
        const a=path[i];const b=path[(i+1)%path_len];
        area+=a.x*b.y-b.x*a.y;
    }
    const sign: f32=if(area>=0) 1 else -1;
    var n=path_len;
    while(n>2){
        var found=false;
        for(0..n)|i|{
            const a=path[ids[(i+n-1)%n]];const b=path[ids[i]];const c=path[ids[(i+1)%n]];
            const turn=cross(a,b,c)*sign;
            if(turn < -0.001)continue;
            var blocked=false;
            if(turn>0.001){
                for(0..n)|j|{
                    if(j==i or j==(i+n-1)%n or j==(i+1)%n)continue;
                    const p=path[ids[j]];
                    if(cross(a,b,p)*sign>0.001 and cross(b,c,p)*sign>0.001 and cross(c,a,p)*sign>0.001){blocked=true;break;}
                }
            }
            if(blocked)continue;
            if(turn>0.001)triangle(a,b,c,color(rgb));
            for(i..n-1)|j|ids[j]=ids[j+1];
            n-=1;found=true;break;
        }
        if(!found)break;
    }
}
fn drawSprite(id: u32,x: f32,y: f32,w: f32,h: f32,angle: f32) void {
    if(id>=atlas.frames.len or h<=0)return;
    const f=atlas.frames[id];
    const dw=if(w>0)w else h*f.w/f.h;
    const p=transform(x,y);
    const origin=vec(dw*f.ax,h*f.ay);
    rl.DrawTexturePro(texture,.{.x=f.x,.y=f.y,.width=f.w,.height=f.h},.{.x=p.x,.y=p.y,.width=dw,.height=h},origin,degrees(angle),white);
    if(debug_enabled and id<=15 and bounds_len<bounds.len){
        bounds[bounds_len]=.{.anchor=p,.origin=origin,.w=dw,.h=h,.angle=angle};
        bounds_len+=1;
    }
}
pub fn sprite(id:u32,x:f32,y:f32,w:f32,h:f32) void { drawSprite(id,x,y,w,h,bank); }
pub fn rider_sprite(id:u32,x:f32,y:f32,w:f32,h:f32,lean:f32) void { drawSprite(id,x,y,w,h,lean); }
pub fn debug_line(ax:f32,ay:f32,bx:f32,by:f32) void { rl.DrawLineEx(transform(ax,ay),transform(bx,by),2,green); }
fn corner(b: Bounds,x:f32,y:f32) rl.Vector2 {
    const p=rotate(vec(x-b.origin.x,y-b.origin.y),b.angle);
    return vec(p.x+b.anchor.x,p.y+b.anchor.y);
}
fn dashed(a:rl.Vector2,b:rl.Vector2) void {
    const dx=b.x-a.x;const dy=b.y-a.y;
    const len=@sqrt(dx*dx+dy*dy);
    if(len<0.001)return;
    var t:f32=0;
    while(t<len):(t+=8){
        const end=@min(t+5,len);
        rl.DrawLineEx(vec(a.x+dx*t/len,a.y+dy*t/len),vec(a.x+dx*end/len,a.y+dy*end/len),1.5,green);
    }
}
pub fn debug_end() void {
    for(bounds[0..bounds_len])|b|{
        const a=corner(b,0,0);const c=corner(b,b.w,0);const d=corner(b,b.w,b.h);const e=corner(b,0,b.h);
        dashed(a,c);dashed(c,d);dashed(d,e);dashed(e,a);
    }
}
fn label(text: [:0]const u8,x:c_int,y:c_int,size:c_int,tint:rl.Color,center:bool) void {
    rl.DrawText(text.ptr,if(center)x-@divTrunc(rl.MeasureText(text.ptr,size),2) else x,y,size,tint);
}
fn number(buf:[]u8,value:u32) []const u8 {
    var raw:[16]u8=undefined;
    const s=std.fmt.bufPrint(&raw,"{d}",.{value}) catch unreachable;
    var n:usize=0;
    for(s,0..) |c,i| {
        if(i!=0 and (s.len-i)%3==0){buf[n]=',';n+=1;}
        buf[n]=c;n+=1;
    }
    return buf[0..n];
}
pub fn prompt() void {
    label("Click here or press SPACE",400,374,33,color(0xe5211a),true);
}
pub fn hud(score:u32,level:u32,target:u32,paused:bool,banner:bool) void {
    best=@max(best,score);
    var buf:[128]u8=undefined;
    var digits:[20]u8=undefined;
    rect(0,0,800,58,0x1552a0);
    label(std.fmt.bufPrintZ(&buf,"Score: {s}",.{number(&digits,score)}) catch unreachable,6,17,23,white,false);
    if(banner)label(std.fmt.bufPrintZ(&buf,"Level {d}",.{level}) catch unreachable,400,222,32,color(0xe5211a),true);
    label(std.fmt.bufPrintZ(&buf,"Level {d}",.{level}) catch unreachable,6,576,20,white,false);
    label(if(target==0)"Exit at NO LIMIT" else std.fmt.bufPrintZ(&buf,"Exit at {s}",.{number(&digits,target)}) catch unreachable,205,576,19,color(0x7dd8ff),false);
    label(std.fmt.bufPrintZ(&buf,"Your Hi-score: {s}",.{number(&digits,best)}) catch unreachable,440,576,19,color(0x7dd8ff),false);
    if(paused){
        rl.DrawRectangle(0,58,800,516,.{.r=32,.g=39,.b=44,.a=170});
        label("Paused",400,263,32,white,true);
        label("P: resume",400,310,20,white,true);
    }
}
pub fn trick_text(result:@import("../tricks.zig").Result,multiplier:u32,points:u32,score:u32,show:bool) void {
    const name=result.name();
    label(name,794-rl.MeasureText(name.ptr,22),17,22,white,false);
    if (!show) return;
    const praise=[_]([]const u8){"Nice","Huge","Great","Sweet","Wicked","Awesome"};
    const category:[]const u8=if(result.jumps>0)"jump" else if(result.huge>0)"air" else if(result.spins>0)"spin" else if(result.flips>0)"flip" else "grab";
    var buf:[128]u8=undefined;
    label(std.fmt.bufPrintZ(&buf,"{s} {s} {d}x: {d}",.{praise[(score/100)%praise.len],category,multiplier,points}) catch unreachable,400,127,32,color(0xe5211a),true);
}
