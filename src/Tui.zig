const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;
const debug = std.debug;
const fs = std.fs;
const posix = std.posix;

const c = @cImport({
    @cInclude("signal.h");
    @cInclude("sys/select.h");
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
allocator: Allocator,

const Self = @This();

pub const Error = error {
  MyTuiError,
} || posix.TermiosGetError || posix.TermiosSetError;

pub fn init(allocator: Allocator) !Self {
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
        .allocator = allocator,
    };
}

pub fn deinit(self: *Self) void {
    _ = self.tty.write("\x1b[?1049l") catch {};  // Switch to main buffer
    posix.tcsetattr(self.tty.handle, .FLUSH, self.original_attr)
      catch @panic("Failed to restore termios");
    self.tty.close();
}

pub fn getch(self: *Self) i32 {
    var read_fds: c.fd_set = undefined;
    var timeout: c.timeval = .{
        .tv_sec = 0,
        .tv_usec = 50_000,
    };  // 50ms timeout

    while (true) {
        if (@atomicLoad(bool, &resized, .unordered)) {
            resized = false;
            self.updateScreenSize();
            return '\x0C'; // ^L
        }

        @memset(std.mem.asBytes(&read_fds), 0);
        c.FD_SET(self.tty.handle, &read_fds);

        const poll_result = c.select(self.tty.handle + 1,
          &read_fds, null, null, &timeout);
        if (poll_result == 0) continue;
        if (poll_result < 0) {
            if (posix.errno(poll_result) == posix.E.INTR) {
                continue;
            }
            self.print("Error: {}\r\n", .{ posix.errno(poll_result) } );
            @panic("Error polling tty");
        }

        var buffer: [1]u8 = undefined;
        _ = self.tty.read(&buffer) catch return 0;

        return buffer[0];
    }
}

pub fn clearScreen(self: *Self) void {
    self.write("\x1b[2J");  // Erase entire display
    self.write("\x1b[H");   // Move cursor to (1,1)
}

pub fn write(self: *Self, bytes: []const u8) void {
    _ = self.tty.write(bytes) catch @panic("Failed to write to console");
}

pub fn print(self: *Self, comptime fmt: []const u8, args: anytype) void {
    const string = std.fmt.allocPrint(self.allocator, fmt, args)
      catch |err| {
        if (err == error.OutOfMemory) {
            @panic("Out of memory");
        } else { unreachable; }
    };
    defer self.allocator.free(string);

    self.write(string);
}

pub fn updateScreenSize(self: *Self) void {
    self.write("\x1b[999C\x1b[999B");  // Move cursor to (999,999)
    self.cols, self.rows = self.getCursorPosition();
}

pub fn getCursorPosition(self: *Self) struct { u32, u32 } {
    self.write("\x1b[6n");  // Report cursor position

    var row_string = std.ArrayList(u8).init(self.allocator);
    defer row_string.deinit();
    var col_string = std.ArrayList(u8).init(self.allocator);
    defer col_string.deinit();

    const State = enum {
        start,
        escape,
        read_row,
        read_col,
        invalid,
    };

    state: switch (State.start) {
        .start => switch (self.getch()) {
            '\x1b' => continue :state .escape,
            else =>  continue :state .invalid,
        },
        .escape => switch (self.getch()) {
            '[' =>  continue :state .read_row,
            else => continue :state .invalid,
        },
        .read_row => {
            const ch = self.getch();
            switch (ch) {
                '0'...'9' => {
                    row_string.append(@intCast(ch))
                      catch @panic("Out of memory");
                    continue :state .read_row;
                },
                ';' =>  continue :state .read_col,
                else => continue :state .invalid,
            }
        },
        .read_col => {
            const ch = self.getch();
            switch (ch) {
                '0'...'9' => {
                    col_string.append(@intCast(ch))
                      catch @panic("Out of memory");
                    continue :state .read_col;
                },
                'R' => {},
                else => continue :state .invalid,
            }
        },
        .invalid => @panic("Invalid response to cursor query"),
    }

    const row = std.fmt.parseUnsigned(u32, row_string.items, 10)
      catch @panic("Invalid response to cursor query");
    const col = std.fmt.parseUnsigned(u32, col_string.items, 10)
      catch @panic("Invalid response to cursor query");

    return . { col, row };
}
