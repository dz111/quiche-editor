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

fn draw(tui: *Tui) void {
    tui.clearScreen();  // Sets cursor to (1,1)

    const filename = "New Buffer";
    const fname_col = (tui.cols - filename.len) / 2;
    tui.write("\x1b[47m");  // Set white background
    tui.write("\x1b[2K");   // Clear line
    tui.write("\x1b[0m");   // Reset text formatting
    tui.write("\x1b[7m");   // Invert colours
    tui.write("  Quiche Editor 0.0.0");
    tui.print("\x1b[{d}G{s}\r\n", .{ fname_col, filename });
    tui.write("\x1b[0m");   // Reset text formatting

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
