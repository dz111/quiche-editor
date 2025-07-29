const std = @import("std");
const assert = std.debug.assert;
const debug = std.debug;
const fs = std.fs;
const posix = std.posix;

const Tui = @import("Tui.zig");

fn isControl(ch: u8) bool {
    return (ch <= 31) or (ch == 127);
}

fn controlKey(ch: u8) u8 {
    return ch & 0x1f;
}

fn drawTitleBar(tui: *Tui, app_name: []const u8, file_name: ?[]const u8, 
dirty: bool) void {
    const dirty_msg = if (dirty) "Modified" else "";
    const left_length = 2 + app_name.len;
    const right_length = dirty_msg.len;

    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const allocator = gpa.allocator();

    const buffer_name = if (file_name) |name|
      std.fmt.allocPrint(allocator, "File: {s}", .{ name }) 
      catch @panic("Out of memory")
      else "New Buffer";

//    var middle_available: isize = @intCast(tui.cols);
//    middle_available -= @intCast(left_length + right_length + 2);

    const middle_avail = @as(isize, @intCast(tui.cols)) - 
@as(isize, @intCast(left_length + right_length + 1));

    if (buffer_name.len > middle_avail) unreachable;

    const buffer_name_col = left_length + 1 +
(@as(usize, @intCast(middle_avail)) - buffer_name.len) / 2;
    const dirty_col = tui.cols - dirty_msg.len - 1;

    tui.write("\x1b[H");  // Set cursor to (1,1)
    tui.write("\x1b[47m");  // Set white background
    tui.write("\x1b[2K");   // Clear line
    tui.write("\x1b[0m");   // Reset text formatting
    tui.write("\x1b[7m");   // Invert colours

    tui.print("  {s}", .{ app_name });
    tui.print("\x1b[{d}G{s}", .{ buffer_name_col, buffer_name });
    tui.print("\x1b[{d}G{s}\r\n", .{ dirty_col, dirty_msg });

    tui.write("\x1b[0m");   // Reset text formatting
}

fn draw(tui: *Tui) void {
    tui.clearScreen();  // Sets cursor to (1,1)
    drawTitleBar(tui, "Quiche Editor 0.0.0", null, true);
    tui.print("screen {d}x{d}\r\n", .{ tui.cols, tui.rows });
}

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const allocator = gpa.allocator();

    var tui = try Tui.init(allocator);
    defer tui.deinit();

    tui.updateScreenSize();
    draw(&tui);

    while (true) {
        const ch = tui.getch();

        draw(&tui);

        switch (ch) {
            0 => @panic("Failed to read from tty"),
            'f' => tui.updateScreenSize(),
            controlKey('q') => return,
            '\x1B' => tui.print("input: escape\r\n", .{}),
//            '\n', '\r' => debug.print("input: return\n", .{}),
//            1...26 => {
//                const code: u8 = @intCast(ch);
//                debug.print("input: ^{c}\r\n",
//                    .{ code + 64 });
//            },
            else => {
                const code: u8 = @intCast(ch);
                tui.print("input: {d} {c}\r\n",
                          .{ ch, code });
            },
        }
    }
}
