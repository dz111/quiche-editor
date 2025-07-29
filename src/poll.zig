const std = @import("std");
const builtin = @import("builtin");
const posix = std.posix;
const native_os = builtin.os.tag;

const c = @cImport({
    @cInclude("sys/select.h");
});

pub const POLLIN  = 0x01;
pub const POLLOUT = 0x04;

pub const PollError = error{
    BadFileDescriptor,
    InvalidArgument
} || posix.PollError;


pub const poll = switch (native_os) {
    .macos => poll_select,
    .windows => poll_windows,
    else => poll_native,
};

fn FD_ZERO(fdset: *c.fd_set) void {
    @memset(std.mem.asBytes(fdset), 0);
}

const FD_SET = c.FD_SET;
const FD_ISSET = c.FD_ISSET;

const pollfd = posix.pollfd;

fn poll_select(fds: []pollfd, timeout: i32) PollError!usize {
    var read_fds: c.fd_set = undefined;
    var write_fds: c.fd_set = undefined;

    FD_ZERO(&read_fds);
    FD_ZERO(&write_fds);

    var max_fd: i32 = 0;

    for (fds) |*pfd| {
        if ((pfd.events & POLLIN) != 0) {
            FD_SET(pfd.fd, &read_fds);
            max_fd = @max(max_fd, pfd.fd);
        }
        if ((pfd.events & POLLOUT) != 0) {
            FD_SET(pfd.fd, &write_fds);
            max_fd = @max(max_fd, pfd.fd);
        }
        pfd.revents = 0;
    }

    var timeout_struct: c.timeval = .{
        .tv_sec = @divTrunc(timeout, 1000),
        .tv_usec = @mod(timeout, 1000) * 1000,
    };

    const result = c.select(max_fd + 1,
                            &read_fds,
                            &write_fds,
                            null,
                            &timeout_struct);
    switch (posix.errno(result)) {
        .SUCCESS => return @intCast(result),
        .INTR => return 0,
        .AGAIN => return error.SystemResources,
        .BADF => return error.BadFileDescriptor,
        .INVAL => return error.InvalidArgument,
        else => |err| return posix.unexpectedErrno(err),
    }
    unreachable;
}

fn poll_windows(fds: []pollfd, timeout: i32) PollError!usize {
    const windows = std.os.windows;
    const SOCKET_ERROR = windows.ws2_32.SOCKET_ERROR;

    const result = windows.poll(fds.ptr, @intCast(fds.len), timeout);
    switch (result) {
        SOCKET_ERROR => switch (windows.ws2_32.WSAGetLastError()) {
            .WSANOTINITIALISED => unreachable,
            .WSAENETDOWN => return error.NetworkSubsystemFailed,
            .WSAENOBUFS => return error.SystemResources,
            else => |err| return windows.unexpectedWSAError(err),
        },
        else => |rc| return @intCast(rc),
    }
}

fn poll_native(fds: []pollfd, timeout: i32) PollError!usize {
    const linux = std.os.linux;
    const cast = std.math.cast;
    const nfds_t = linux.nfds_t;

    const fds_count = cast(nfds_t, fds.len) orelse return error.SystemResources;
    const rc = linux.poll(fds.ptr, fds_count, timeout);
    switch (posix.errno(rc)) {
        .SUCCESS => return @intCast(rc),
        .FAULT => unreachable,
        .INTR => return 0,
        .INVAL => return error.InvalidArgument,
        .AGAIN => return error.SystemResources,
        else => |err| return posix.unexpectedErrno(err),
    }
    unreachable;
}
