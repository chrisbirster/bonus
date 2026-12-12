const native = @import("main.zig");
pub fn main() !void {
    try native.run(6);
}
