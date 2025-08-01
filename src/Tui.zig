const std = @import("std");
const assert = std.debug.assert;
const debug = std.debug;
const fs = std.fs;
const posix = std.posix;

const poll = @import("poll.zig").poll;
const POLLIN = @import("poll.zig").POLLIN;
const POLLOUT = @import("poll.zig").POLLOUT;

const c = @cImport({
    @cInclude("signal.h");
});

var resized = false;

fn handleSigwinch(_: i32) callconv(.c) void {
    @atomicStore(bool, &resized, true, .unordered);
}

// const Tui = struct {

cols: u32,
rows: u32,
tty: fs.File,
original_attr: posix.termios,

const Self = @This();

pub const Error = error {
  MyTuiError,
} || posix.TermiosGetError || posix.TermiosSetError;

pub fn init() !Self {
    const tty = try fs.cwd().openFile("/dev/tty",
                                      .{ .mode = .read_write });

    const original_attr = try posix.tcgetattr(tty.handle);

    var raw = original_attr;

    raw.lflag.ECHO = false;    // Turn off echo
    raw.lflag.ICANON = false;  // Turn off canonical mode
    raw.lflag.ISIG = false;    // Don't send SIGINT & SIGTSTP (^C and ^Z)
    raw.lflag.IEXTEN = false;  // Don't process ^O (macos) and ^V

    raw.iflag.IXON = false;    // Don't process ^S and ^Q
    raw.iflag.ICRNL = false;   // Don't add CR on input of NL
    raw.iflag.BRKINT = false;  // Don't send SIGINT on break condition
    raw.iflag.INPCK = false;   // Disable parity checking
    raw.iflag.ISTRIP = false;  // Disable stripping of 8th bit

    raw.oflag.OPOST = false;   // Don't add CR on output of NL

    raw.cc[@intFromEnum(posix.V.TIME)] = 0;
    raw.cc[@intFromEnum(posix.V.MIN)] = 1;

    try posix.tcsetattr(tty.handle, .FLUSH, raw);

    _ = try tty.write("\x1b[?1049h"); // Switch to alternate screen buffer

    const sigact_winch = posix.Sigaction{
        .handler = .{ .handler = handleSigwinch },
        .mask = posix.empty_sigset,
        .flags = 0,
    };
    posix.sigaction(posix.SIG.WINCH, &sigact_winch, null);

    return .{
        .cols = 1,
        .rows = 1,
        .tty = tty,
        .original_attr = original_attr,
    };
}

pub fn deinit(self: *Self) void {
    _ = self.tty.write("\x1b[?1049l") catch {};  // Switch to main buffer
    posix.tcsetattr(self.tty.handle, .FLUSH, self.original_attr)
      catch @panic("Failed to restore termios");
    self.tty.close();
}

fn ttyRead(self: *Self) u8 {
    var buffer: [1]u8 = undefined;
    _ = self.tty.read(&buffer) catch return 0;
    return buffer[0];
}

pub fn getch(self: *Self) i32 {
    var fds = [_]posix.pollfd{
        .{
            .fd = self.tty.handle,
            .events = POLLIN,
            .revents = 0,
        },
    };

    while (true) {
        if (@atomicLoad(bool, &resized, .unordered)) {
            resized = false;
            self.updateScreenSize();
            return '\x0C'; // ^L
        }

        const poll_result = poll(&fds, 100) catch @panic("");
        if (poll_result == 0) continue;

        return self.ttyRead();
    }
}

pub fn write(self: *Self, bytes: []const u8) void {
    _ = self.tty.write(bytes) catch @panic("Failed to write to console");
}

pub fn print(self: *Self, comptime fmt: []const u8, args: anytype) void {
    const writer = self.tty.writer();
    writer.print(fmt, args) catch @panic("Failed to write to console");
}

/// Set the cursor position where (0, 0) is top-left corner
/// If x or y is negative, then that component is not set
pub fn setCursor(self: *Self, x: i64, y: i64) void {
    if (x >= 0) self.print("\x1b[{d}G", .{ x + 1 });
    if (y >= 0) self.print("\x1b[{d}d", .{ y + 1 });
}

pub fn setBackground(self: *Self) void {
    self.write("\x1b[47m");
}

pub fn resetTextFormat(self: *Self) void {
    self.write("\x1b[0m");
}

pub fn invertTextColours(self: *Self) void {
    self.write("\x1b[7m");
}

pub fn clearScreen(self: *Self) void {
    self.write("\x1b[2J");
}

pub fn clearLine(self: *Self) void {
    self.write("\x1b[2K");
}

pub fn updateScreenSize(self: *Self) void {
    self.setCursor(999, 999);
    self.cols, self.rows = self.getCursorPosition();
}

pub fn getCursorPosition(self: *Self) struct { u32, u32 } {
    self.write("\x1b[6n");  // Report cursor position

    var row_string = std.BoundedArray(u8, 16){};
    var col_string = std.BoundedArray(u8, 16){};

    const State = enum {
        start,
        escape,
        read_row,
        read_col,
        invalid,
    };

    state: switch (State.start) {
        .start => switch (self.ttyRead()) {
            '\x1b' => continue :state .escape,
            else =>  continue :state .invalid,
        },
        .escape => switch (self.ttyRead()) {
            '[' =>  continue :state .read_row,
            else => continue :state .invalid,
        },
        .read_row => {
            switch (self.ttyRead()) {
                '0'...'9' =>  |ch| {
                    row_string.append(@intCast(ch))
                      catch continue :state .invalid;
                    continue :state .read_row;
                },
                ';' =>  continue :state .read_col,
                else => continue :state .invalid,
            }
        },
        .read_col => {
            switch (self.ttyRead()) {
                '0'...'9' => |ch| {
                    col_string.append(@intCast(ch))
                      catch continue :state .invalid;
                    continue :state .read_col;
                },
                'R' => {},
                else => continue :state .invalid,
            }
        },
        .invalid => @panic("Invalid response to cursor query"),
    }

    const row = std.fmt.parseUnsigned(u32, row_string.slice(), 10)
      catch @panic("Invalid response to cursor query");
    const col = std.fmt.parseUnsigned(u32, col_string.slice(), 10)
      catch @panic("Invalid response to cursor query");

    return . { col, row };
}
