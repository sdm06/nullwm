const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;
const river = wayland.client.river;

extern "c" fn system(command: [*:0]const u8) c_int;

// XKB Keysyms
const KEY_Return = 0xff0d;
const KEY_q = 0x0071;
const KEY_j = 0x006a;
const KEY_d = 0x0064;
const KEY_v = 0x0076;
const KEY_p = 0x0070;
const KEY_s = 0x0073;
const KEY_BackSpace = 0xff08;

const Window = struct {
    wm_window: *river.WindowV1,
    node: *river.NodeV1,
    closed: bool = false,
};

const Output = struct {
    wm_output: *river.OutputV1,
    width: i32 = 1280,
    height: i32 = 800,
    usable_y: i32 = 48,
    usable_h: i32 = 752,
};

const Context = struct {
    allocator: std.mem.Allocator,
    wm: ?*river.WindowManagerV1 = null,
    xkb: ?*river.XkbBindingsV1 = null,
    layer_shell: ?*river.LayerShellV1 = null,
    seat: ?*river.SeatV1 = null,

    windows: std.ArrayList(*Window) = .empty,
    outputs: std.ArrayList(*Output) = .empty,
    focused: ?*Window = null,

    bind_term: ?*river.XkbBindingV1 = null,
    bind_close: ?*river.XkbBindingV1 = null,
    bind_next: ?*river.XkbBindingV1 = null,
    bind_launcher: ?*river.XkbBindingV1 = null,
    bind_clip: ?*river.XkbBindingV1 = null,
    bind_pass: ?*river.XkbBindingV1 = null,
    bind_shot: ?*river.XkbBindingV1 = null,
    bind_power: ?*river.XkbBindingV1 = null,

    fn spawnSh(cmd: [:0]const u8) void {
        _ = system(cmd.ptr);
    }

    fn startDesktopEnv() void {
        spawnSh("pgrep -f 'foot --server' >/dev/null || foot --server >/dev/null 2>&1 & pgrep -x swww-daemon >/dev/null || swww-daemon & sleep 0.2 && swww img /usr/share/backgrounds/xfce/076.png & pkill -x yambar; yambar & pkill -x mako; mako & pgrep -x wlsunset >/dev/null || wlsunset -l 52.4 -L 16.9 & pgrep -f 'wl-paste.*cliphist' >/dev/null || { wl-paste --type text --watch cliphist store & wl-paste --type image --watch cliphist store & } pgrep -x swayidle >/dev/null || swayidle -w before-sleep \"$HOME/.local/bin/lockscreen\" &");
    }
};

fn registryListener(registry: *wl.Registry, event: wl.Registry.Event, ctx: *Context) void {
    switch (event) {
        .global => |global| {
            if (std.mem.orderZ(u8, global.interface, river.WindowManagerV1.interface.name) == .eq) {
                ctx.wm = registry.bind(global.name, river.WindowManagerV1, 1) catch return;
                ctx.wm.?.setListener(*Context, wmListener, ctx);
            } else if (std.mem.orderZ(u8, global.interface, river.XkbBindingsV1.interface.name) == .eq) {
                ctx.xkb = registry.bind(global.name, river.XkbBindingsV1, 1) catch return;
            } else if (std.mem.orderZ(u8, global.interface, river.LayerShellV1.interface.name) == .eq) {
                ctx.layer_shell = registry.bind(global.name, river.LayerShellV1, 1) catch return;
            }
        },
        .global_remove => {},
    }
}

fn wmListener(wm: *river.WindowManagerV1, event: river.WindowManagerV1.Event, ctx: *Context) void {
    switch (event) {
        .window => |ev| {
            const win = ctx.allocator.create(Window) catch return;
            const node = ev.id.getNode() catch return;
            win.* = .{ .wm_window = ev.id, .node = node };
            ev.id.setListener(*Context, windowListener, ctx);
            ctx.windows.append(ctx.allocator, win) catch return;
            ctx.focused = win;
        },
        .output => |ev| {
            const out = ctx.allocator.create(Output) catch return;
            out.* = .{ .wm_output = ev.id };
            ev.id.setListener(*Output, outputListener, out);
            ctx.outputs.append(ctx.allocator, out) catch return;
        },
        .seat => |ev| {
            ctx.seat = ev.id;
            setupBindings(ctx);
        },
        .manage_start => {
            var i: usize = 0;
            while (i < ctx.windows.items.len) {
                const w = ctx.windows.items[i];
                if (w.closed) {
                    w.node.destroy();
                    w.wm_window.destroy();
                    _ = ctx.windows.orderedRemove(i);
                    if (ctx.focused == w) {
                        ctx.focused = if (ctx.windows.items.len > 0) ctx.windows.items[ctx.windows.items.len - 1] else null;
                    }
                    ctx.allocator.destroy(w);
                } else {
                    i += 1;
                }
            }

            if (ctx.seat) |seat| {
                if (ctx.focused) |f| seat.focusWindow(f.wm_window);
            }

            const out_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].width else 1280;
            const out_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_h else 752;
            const gap: i32 = 8;
            const border: i32 = 2;
            const count = ctx.windows.items.len;

            if (count == 1) {
                const w = out_w - (gap * 2) - (border * 2);
                const h = out_h - (gap * 2) - (border * 2);
                ctx.windows.items[0].wm_window.proposeDimensions(@max(1, w), @max(1, h));
            } else if (count > 1) {
                const master_w = @divTrunc(out_w, 2) - gap - @divTrunc(gap, 2) - (border * 2);
                const master_h = out_h - (gap * 2) - (border * 2);
                ctx.windows.items[0].wm_window.proposeDimensions(@max(1, master_w), @max(1, master_h));

                const stack_count: i32 = @intCast(count - 1);
                const stack_w = (out_w - @divTrunc(out_w, 2)) - gap - @divTrunc(gap, 2) - (border * 2);
                const total_stack_h = out_h - (gap * (stack_count + 1));
                const each_h = @divTrunc(total_stack_h, stack_count) - (border * 2);

                for (ctx.windows.items[1..]) |win| {
                    win.wm_window.proposeDimensions(@max(1, stack_w), @max(1, each_h));
                }
            }

            wm.manageFinish();
        },
        .render_start => {
            const out_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].width else 1280;
            const out_y: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_y else 48;
            const out_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_h else 752;
            const gap: i32 = 8;
            const border: i32 = 2;
            const count = ctx.windows.items.len;

            for (ctx.windows.items, 0..) |win, idx| {
                const is_focused = (ctx.focused == win);
                const r: u32 = if (is_focused) 0x47474747 else 0x2e2e2e2e;
                const g: u32 = if (is_focused) 0x80808080 else 0x35353535;
                const b: u32 = if (is_focused) 0x61616161 else 0x31313131;
                win.wm_window.setBorders(.{ .top = true, .bottom = true, .left = true, .right = true }, border, r, g, b, 0xffffffff);

                if (count == 1 or idx == 0) {
                    win.node.setPosition(gap + border, out_y + gap + border);
                } else {
                    const stack_idx: i32 = @intCast(idx - 1);
                    const stack_count: i32 = @intCast(count - 1);
                    const stack_x = @divTrunc(out_w, 2) + @divTrunc(gap, 2) + border;
                    const slot_h = @divTrunc(out_h - gap, stack_count);
                    const stack_y = out_y + gap + (stack_idx * slot_h) + border;
                    win.node.setPosition(stack_x, stack_y);
                }
            }

            wm.renderFinish();
        },
        else => {},
    }
}

fn windowListener(win: *river.WindowV1, event: river.WindowV1.Event, ctx: *Context) void {
    switch (event) {
        .closed => {
            for (ctx.windows.items) |w| {
                if (w.wm_window == win) {
                    w.closed = true;
                    break;
                }
            }
        },
        else => {},
    }
}

fn outputListener(_: *river.OutputV1, event: river.OutputV1.Event, out: *Output) void {
    switch (event) {
        .dimensions => |dim| {
            out.width = dim.width;
            out.height = dim.height;
            out.usable_y = 48;
            out.usable_h = @max(100, dim.height - 48);
        },
        else => {},
    }
}

fn bindKey(xkb: *river.XkbBindingsV1, seat: *river.SeatV1, sym: u32, mods: river.SeatV1.Modifiers, ctx: *Context) ?*river.XkbBindingV1 {
    if (xkb.getXkbBinding(seat, sym, mods)) |b| {
        b.setListener(*Context, bindingListener, ctx);
        b.enable();
        return b;
    } else |_| return null;
}

fn setupBindings(ctx: *Context) void {
    const xkb = ctx.xkb orelse return;
    const seat = ctx.seat orelse return;

    const mod: river.SeatV1.Modifiers = .{ .mod1 = true };
    const mod_shift: river.SeatV1.Modifiers = .{ .mod1 = true, .shift = true };

    ctx.bind_term = bindKey(xkb, seat, KEY_Return, mod, ctx);
    ctx.bind_close = bindKey(xkb, seat, KEY_q, mod, ctx);
    ctx.bind_next = bindKey(xkb, seat, KEY_j, mod, ctx);
    ctx.bind_launcher = bindKey(xkb, seat, KEY_d, mod, ctx);
    ctx.bind_clip = bindKey(xkb, seat, KEY_v, mod, ctx);
    ctx.bind_pass = bindKey(xkb, seat, KEY_p, mod, ctx);
    ctx.bind_shot = bindKey(xkb, seat, KEY_s, mod, ctx);
    ctx.bind_power = bindKey(xkb, seat, KEY_BackSpace, mod_shift, ctx);
}

fn bindingListener(binding: *river.XkbBindingV1, event: river.XkbBindingV1.Event, ctx: *Context) void {
    switch (event) {
        .pressed => {
            if (binding == ctx.bind_term) {
                Context.spawnSh("(footclient || foot) &");
            } else if (binding == ctx.bind_close) {
                if (ctx.focused) |f| f.wm_window.close();
            } else if (binding == ctx.bind_next) {
                if (ctx.windows.items.len > 1) {
                    for (ctx.windows.items, 0..) |w, idx| {
                        if (w == ctx.focused) {
ctx.focused = ctx.windows.items[(idx + 1) % ctx.windows.items.len];
if (ctx.wm) |wm| wm.manageDirty();
break;
}
}
}
} else if (binding == ctx.bind_launcher) {
Context.spawnSh("fuzzel &");
} else if (binding == ctx.bind_clip) {
Context.spawnSh("cliphist list | fuzzel --dmenu --prompt='Clipboard > ' | cliphist decode | wl-copy &");
} else if (binding == ctx.bind_pass) {
Context.spawnSh("$HOME/.local/bin/passmenu &");
} else if (binding == ctx.bind_shot) {
                Context.spawnSh("grim -g \"$(slurp -d -c #478061ff -b #1b1f1d88)\" - | wl-copy && notify-send Screenshot Copied &");
} else if (binding == ctx.bind_power) {
Context.spawnSh("$HOME/.local/bin/powermenu &");
}
},
else => {},
}
}
pub fn main() !void {
var gpa = std.heap.DebugAllocator(.{}){};
defer _ = gpa.deinit();
const display = try wl.Display.connect(null);
defer display.disconnect();
var ctx = Context{ .allocator = gpa.allocator() };
const registry = try display.getRegistry();
defer registry.destroy();
registry.setListener(*Context, registryListener, &ctx);
if (display.roundtrip() != .SUCCESS) return error.RoundtripFailed;
if (ctx.wm == null) return error.MissingProtocol;
Context.startDesktopEnv();
while (display.dispatch() == .SUCCESS) {}
}
