const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;
const debug = std.debug;
const fs = std.fs;
const posix = std.posix;

const Tui = @import("Tui.zig");

inline fn isControl(ch: u8) bool {
    return (ch <= 31) or (ch == 127);
}

inline fn controlKey(ch: u8) u8 {
    return ch & 0x1f;
}

const Element = struct {
    text: []const u8,
    fmtd_text: ?[]const u8 = null,
    alignment: Alignment = .left,
    expand: u32 = 0,
    margin_left: u32 = 0,
    margin_right: u32 = 0,
    cull: usize = 0,
};

const SizedElement = struct {
    text: []const u8,
    fmtd_text: []const u8,
    box_left: u32,
    box_right: u32,
    text_left: u32,
    text_right: u32,
};

const Alignment = enum {
    no_expand,
    left,
    centre,
    right,
};

fn sizeElements1D(elements: []const Element,
                  size_avail: u32,
                  cull_level: usize,
                  allocator: std.mem.Allocator) ![]SizedElement {
    var sized = std.ArrayList(SizedElement).init(allocator);
    defer sized.deinit();

    var total_units: u32 = 0;
    var expand_size_avail: i64 = @intCast(size_avail);
    for (elements) |el| {
        if (el.cull != 0 and el.cull < cull_level) continue;
        total_units += el.expand;
        if (el.expand == 0) {
            expand_size_avail -= el.margin_left;
            expand_size_avail -= @as(i64, @intCast(el.text.len));
            expand_size_avail -= el.margin_right;
        }
    }

    if (expand_size_avail < 0) return error.InsufficientSpace;

    const size_per_unit = @as(u32, @intCast(expand_size_avail)) / total_units;

    var cursor: u32 = 0;
    for (elements) |el| {
        if (el.cull != 0 and el.cull < cull_level) continue;

        const box_left: u32 = cursor;
        var box_right: u32 = undefined;
        var text_left: u32 = undefined;
        var text_right: u32 = undefined;
        const text_len: u32 = @intCast(el.text.len);

        const min_reqd_size: u32 = el.margin_left + text_len + el.margin_right;
        var element_width: u32 = min_reqd_size;
        if (el.expand != 0) {
            element_width = el.expand * size_per_unit;
            if (element_width < min_reqd_size) {
                return error.InsufficientSpace;
            }
        }
        box_right = box_left + element_width;
        switch (el.alignment) {
            .no_expand => {
                text_left = box_left + el.margin_left;
                text_right = text_left + text_len;
            },
            .left => {
                text_left = box_left + el.margin_left;
                text_right = text_left + text_len;
            },
            .centre => {
                text_left = box_left + el.margin_left +
                  (element_width - @as(u32, @intCast(el.text.len))) / 2;
                text_right = text_left + text_len;
            },
            .right => {
                text_right = box_right - el.margin_right;
                text_left = text_right - text_len;
            },
        }

        cursor = box_right;

        try sized.append(.{
            .text = el.text,
            .fmtd_text = el.fmtd_text orelse el.text,
            .box_left = box_left,
            .box_right = box_right,
            .text_left = text_left,
            .text_right = text_right,
        });
    }

    return try sized.toOwnedSlice();
}

fn drawTitleBar(tui: *Tui, app_name: []const u8, file_name: ?[]const u8, 
                dirty: bool, allocator: Allocator) void {
    const buffer_name = if (file_name) |name|
      std.fmt.allocPrint(allocator, "File: {s}", .{ name }) 
      catch @panic("Out of memory")
      else "New Buffer";

    const elements = [_]Element{
        .{
            .text = app_name,
            .alignment = .no_expand,
            .margin_left = 1,
            .margin_right = 0,
            .cull = 1,
        },
        .{
            .text = buffer_name,
            .alignment = .centre,
            .expand = 1,
            .margin_left = 1,
            .margin_right = 1,
            .cull = 0,
        },
        .{
            .text = if (dirty) "Modified" else "",
            .alignment = .no_expand,
            .margin_left = 1,
            .margin_right = 1,
            .cull = 2,
        },
    };


    tui.write("\x1b[H");  // Set cursor to (1,1)
    tui.write("\x1b[47m");  // Set white background
    tui.write("\x1b[2K");   // Clear line
    tui.write("\x1b[0m");   // Reset text formatting
    tui.write("\x1b[7m");   // Invert colours

    var sized: ?[]SizedElement = null;
    for (0..4) |cull| {
        sized = sizeElements1D(&elements, tui.cols, cull, allocator)
          catch |err| switch (err) {
            error.InsufficientSpace => continue,
            else => @panic("System error"),
        };
        break;
    }
    defer if (sized) |sized_elements| allocator.free(sized_elements);

    if (sized) |sized_elements| {
        for (sized_elements) |el| {
            tui.print("\x1b[{d}G{s}", .{ 1 + el.text_left, el.fmtd_text });
        }
    }

    tui.write("\x1b[0m");   // Reset text formatting
    tui.write("\r\n");
}

var is_dirty = false;
var last_code: u8 = 0;

fn draw(tui: *Tui, allocator: Allocator) void {
    tui.clearScreen();  // Sets cursor to (1,1)
    drawTitleBar(tui, "Quiche Editor 0.0.0", null, is_dirty, allocator);
    tui.print("screen {d}x{d}\r\n", .{ tui.cols, tui.rows });
    if (last_code != 0) {
        tui.print("input: {d} {c}\r\n", .{ last_code, last_code });
    }
}

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var tui = try Tui.init(allocator);
    defer tui.deinit();

    tui.updateScreenSize();

    while (true) {
        draw(&tui, allocator);

        const ch = tui.getch();

        switch (ch) {
            0 => @panic("Failed to read from tty"),
            controlKey('L') => {},
            controlKey('X') => return,
            controlKey('S') => is_dirty = false,

            'f' => tui.updateScreenSize(),
            '\x1B' => tui.print("input: escape\r\n", .{}),
            else => {
                last_code = @intCast(ch);
                is_dirty = true;
            },
        }
    }
}
