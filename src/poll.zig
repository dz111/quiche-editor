const std = @import("std");
const builtin = @import("builtin");
const posix = std.posix;

const c = @cImport({
    @cInclude("sys/select.h");
});

pub const POLLIN  = 0x01;
pub const POLLOUT = 0x04;


fn FD_ZERO(fdset: *c.fd_set) void {
    @memset(std.mem.asBytes(fdset), 0);
}

const FD_SET = c.FD_SET;
const FD_ISSET = c.FD_ISSET;

//struct pollfd {
//  int fd;
//  short events;  //events queried
//  short revents; //events returned
//}

pub const poll = if (builtin.target.os.tag == .macos) poll_macos
                 else posix.poll;

pub fn poll_macos(fds: []posix.pollfd, timeout: i32) posix.PollError!usize {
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
//@TODO: Returning 0 here is not consistent with posix.poll
//       but it is essential to quickly responding to sigwinch
        .INTR => return 0,
        .AGAIN => return error.SystemResources,
        else => |err| return posix.unexpectedErrno(err),
    }
    unreachable;
}

