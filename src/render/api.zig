const builtin = @import("builtin");
// Same Zig game and projection code, platform-specific drawing calls.
const backend = if (builtin.target.cpu.arch == .wasm32) @import("web_api.zig") else @import("raylib_backend.zig");
pub const debug_begin = backend.debug_begin;
pub const debug_end = backend.debug_end;
pub const debug_line = backend.debug_line;
pub const rect = backend.rect;
pub const world_begin = backend.world_begin;
pub const world_end = backend.world_end;
pub const path_begin = backend.path_begin;
pub const path_point = backend.path_point;
pub const path_fill = backend.path_fill;
pub const sprite = backend.sprite;
pub const hud = backend.hud;
pub const trick_text = backend.trick_text;
pub const rider_sprite = backend.rider_sprite;
