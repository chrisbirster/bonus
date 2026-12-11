// Only the drawing subset used by Bonus is imported from the browser.
pub extern "env" fn debug_begin(enabled: u32) void;
pub extern "env" fn debug_end() void;
pub extern "env" fn debug_line(ax: f32, ay: f32, bx: f32, by: f32) void;
pub extern "env" fn rect(x: f32, y: f32, w: f32, h: f32, rgb: u32) void;
pub extern "env" fn world_begin(bank: f32, pivot_x: f32, pivot_y: f32) void;
pub extern "env" fn world_end() void;
pub extern "env" fn path_begin(x: f32, y: f32) void;
pub extern "env" fn path_point(x: f32, y: f32) void;
pub extern "env" fn path_fill(rgb: u32) void;
pub extern "env" fn sprite(id: u32, x: f32, y: f32, w: f32, h: f32) void;
pub extern "env" fn hud(score: u32, level_number: u32, target: u32, crashed: u32, paused: u32, banner: u32) void;
pub extern "env" fn trick_text(spins: u32, flips: u32, grabs: u32, jumps: u32, multiplier: u32, points: u32) void;
pub extern "env" fn rider_sprite(id: u32, x: f32, y: f32, w: f32, h: f32, lean: f32) void;
