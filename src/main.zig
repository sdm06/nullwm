const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;
const river = wayland.client.river;

const FILE = opaque {};
const XkbContext = opaque {};
const XkbKeymap = opaque {};
const XkbRuleNames = extern struct {
    rules: ?[*:0]const u8 = null,
    model: ?[*:0]const u8 = null,
    layout: ?[*:0]const u8 = null,
    variant: ?[*:0]const u8 = null,
    options: ?[*:0]const u8 = null,
};

extern "c" fn system(command: [*:0]const u8) c_int;
extern "c" fn fopen(pathname: [*:0]const u8, mode: [*:0]const u8) ?*FILE;
extern "c" fn fwrite(ptr: [*]const u8, size: usize, nmemb: usize, stream: *FILE) usize;
extern "c" fn fclose(stream: *FILE) c_int;
extern "c" fn fileno(stream: *FILE) c_int;
extern "c" fn rewind(stream: *FILE) void;
extern "c" fn tmpfile() ?*FILE;
extern "c" fn free(ptr: ?*anyopaque) void;

extern "c" fn xkb_context_new(flags: c_int) ?*XkbContext;
extern "c" fn xkb_keymap_new_from_names(ctx: *XkbContext, names: *const XkbRuleNames, flags: c_int) ?*XkbKeymap;
extern "c" fn xkb_keymap_get_as_string(keymap: *XkbKeymap, format: c_int) ?[*:0]u8;

// Standard & XF86 XKB Keysyms
const KEY_Return = 0xff0d;
const KEY_BackSpace = 0xff08;
const KEY_Escape = 0xff1b;
const KEY_space = 0x0020;
const KEY_Shift_L = 0xffe1;
const KEY_Alt_L = 0xffe9;
const KEY_Meta_L = 0xffe7;

const KEY_1 = 0x0031;
const KEY_0 = 0x0030;
const KEY_b = 0x0062;
const KEY_d = 0x0064;
const KEY_e = 0x0065;
const KEY_f = 0x0066;
const KEY_h = 0x0068;
const KEY_j = 0x006a;
const KEY_k = 0x006b;
const KEY_l = 0x006c;
const KEY_n = 0x006e;
const KEY_p = 0x0070;
const KEY_q = 0x0071;
const KEY_r = 0x0072;
const KEY_s = 0x0073;
const KEY_t = 0x0074;
const KEY_v = 0x0076;
const KEY_y = 0x0079;
const KEY_z = 0x007a;

const XF86_AudioLowerVolume = 0x1008ff11;
const XF86_AudioMute = 0x1008ff12;
const XF86_AudioRaiseVolume = 0x1008ff13;
const XF86_MonBrightnessUp = 0x1008ff02;
const XF86_MonBrightnessDown = 0x1008ff03;
const XF86_KbdBrightnessDown = 0x1008ff06;
const XF86_KbdBrightnessUp = 0x1008ff05;

const Window = struct {
    wm_window: *river.WindowV1,
    node: *river.NodeV1,
    title: [128]u8 = @splat(0),
    title_len: usize = 0,
    tags: u32 = 1,
    floating: bool = false,
    fullscreen: bool = false,
    float_x: i32 = 160,
    float_y: i32 = 100,
    float_w: i32 = 960,
    float_h: i32 = 600,
    closed: bool = false,
};

const Output = struct {
    wm_output: *river.OutputV1,
    layer_output: ?*river.LayerShellOutputV1 = null,
    width: i32 = 1920,
    height: i32 = 1200,
    usable_x: i32 = 0,
    usable_y: i32 = 48,
    usable_w: i32 = 1920,
    usable_h: i32 = 1152,
    has_layer_area: bool = false,
};

fn writeFileC(path: [*:0]const u8, data: []const u8) void {
    const f = fopen(path, "w") orelse return;
    defer _ = fclose(f);
    if (data.len > 0) _ = fwrite(data.ptr, 1, data.len, f);
}

const Context = struct {
    allocator: std.mem.Allocator,
    wm: ?*river.WindowManagerV1 = null,
    xkb: ?*river.XkbBindingsV1 = null,
    layer_shell: ?*river.LayerShellV1 = null,
    xkb_config: ?*river.XkbConfigV1 = null,
    keymap_us_ua: ?*river.XkbKeymapV1 = null,
    seat: ?*river.SeatV1 = null,

    windows: std.ArrayList(*Window) = .empty,
    outputs: std.ArrayList(*Output) = .empty,
    keyboards: std.ArrayList(*river.XkbKeyboardV1) = .empty,
    focused: ?*Window = null,

    active_tags: u32 = 1,
    master_ratio: f32 = 0.50,
    is_ua: bool = false,

    b_term: ?*river.XkbBindingV1 = null,
    b_close: ?*river.XkbBindingV1 = null,
    b_reload: ?*river.XkbBindingV1 = null,
    b_lock: ?*river.XkbBindingV1 = null,
    b_next: ?*river.XkbBindingV1 = null,
    b_prev: ?*river.XkbBindingV1 = null,
    b_zoom: ?*river.XkbBindingV1 = null,
    b_dec_ratio: ?*river.XkbBindingV1 = null,
    b_inc_ratio: ?*river.XkbBindingV1 = null,
    b_float: ?*river.XkbBindingV1 = null,
    b_full: ?*river.XkbBindingV1 = null,
    b_launcher: ?*river.XkbBindingV1 = null,
    b_clip: ?*river.XkbBindingV1 = null,
    b_pass: ?*river.XkbBindingV1 = null,
    b_shot: ?*river.XkbBindingV1 = null,
    b_shot_full: ?*river.XkbBindingV1 = null,
    b_mpv: ?*river.XkbBindingV1 = null,
    b_newsboat: ?*river.XkbBindingV1 = null,
    b_tmux: ?*river.XkbBindingV1 = null,
    b_power: ?*river.XkbBindingV1 = null,
    b_power_esc: ?*river.XkbBindingV1 = null,
    b_quit: ?*river.XkbBindingV1 = null,
    b_all_tags: ?*river.XkbBindingV1 = null,
    b_btop: ?*river.XkbBindingV1 = null,
    b_vsv: ?*river.XkbBindingV1 = null,

    b_vol_up: ?*river.XkbBindingV1 = null,
    b_vol_down: ?*river.XkbBindingV1 = null,
    b_vol_mute: ?*river.XkbBindingV1 = null,
    b_mon_up: ?*river.XkbBindingV1 = null,
    b_mon_down: ?*river.XkbBindingV1 = null,
    b_kbd_up: ?*river.XkbBindingV1 = null,
    b_kbd_down: ?*river.XkbBindingV1 = null,
    b_lang_1: ?*river.XkbBindingV1 = null,
    b_lang_2: ?*river.XkbBindingV1 = null,
    b_lang_3: ?*river.XkbBindingV1 = null,

    b_tag_focus: [9]?*river.XkbBindingV1 = @splat(null),
    b_tag_move: [9]?*river.XkbBindingV1 = @splat(null),

    fn spawnSh(cmd: [:0]const u8) void {
        _ = system(cmd.ptr);
    }

    fn initKeymap(self: *Context) void {
        const xc = self.xkb_config orelse return;
        const xctx = xkb_context_new(0) orelse return;
        const names = XkbRuleNames{
            .layout = "us,ua",
            .options = "grp:alt_shift_toggle",
        };
        const km = xkb_keymap_new_from_names(xctx, &names, 0) orelse return;
        const str = xkb_keymap_get_as_string(km, 1) orelse return;
        defer free(str);

        const slice = std.mem.span(str);
        const tf = tmpfile() orelse return;
        defer _ = fclose(tf);
        _ = fwrite(slice.ptr, 1, slice.len, tf);
        rewind(tf);

        self.keymap_us_ua = xc.createKeymap(fileno(tf), .text_v1) catch null;
    }

    fn isVisible(self: *Context, win: *Window) bool {
        return !win.closed and (win.tags & self.active_tags) != 0;
    }

    fn firstVisible(self: *Context) ?*Window {
        for (self.windows.items) |w| {
            if (self.isVisible(w)) return w;
        }
        return null;
    }

    fn exportBarState(self: *Context) void {
        var occupied: u32 = 0;
        for (self.windows.items) |w| {
            if (!w.closed) occupied |= w.tags;
        }

        var buf: [64]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "{d} {d}\n", .{ self.active_tags, occupied }) catch "1 0\n";
        writeFileC("/tmp/nullwm_tags", line);

        if (self.focused) |f| {
            writeFileC("/tmp/nullwm_title", f.title[0..f.title_len]);
        } else {
            writeFileC("/tmp/nullwm_title", "");
        }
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
            } else if (std.mem.orderZ(u8, global.interface, river.XkbConfigV1.interface.name) == .eq) {
                ctx.xkb_config = registry.bind(global.name, river.XkbConfigV1, 1) catch return;
                ctx.initKeymap();
                ctx.xkb_config.?.setListener(*Context, xkbConfigListener, ctx);
            }
        },
        .global_remove => {},
    }
}

fn xkbConfigListener(_: *river.XkbConfigV1, event: river.XkbConfigV1.Event, ctx: *Context) void {
    switch (event) {
        .xkb_keyboard => |ev| {
            if (ctx.keymap_us_ua) |km| {
                ev.id.setKeymap(km);
                ev.id.setLayoutByIndex(if (ctx.is_ua) 1 else 0);
            }
            ev.id.setListener(*Context, xkbKeyboardListener, ctx);
            ctx.keyboards.append(ctx.allocator, ev.id) catch {};
        },
        else => {},
    }
}

fn xkbKeyboardListener(_: *river.XkbKeyboardV1, event: river.XkbKeyboardV1.Event, ctx: *Context) void {
    switch (event) {
        .layout => |ev| {
            const now_ua = (ev.index == 1);
            if (now_ua != ctx.is_ua) {
                ctx.is_ua = now_ua;
                if (ctx.is_ua) {
                    writeFileC("/tmp/river_lang", "UA\n");
                    Context.spawnSh("notify-send -t 1000 'Layout' 'UA' &");
                } else {
                    writeFileC("/tmp/river_lang", "EN\n");
                    Context.spawnSh("notify-send -t 1000 'Layout' 'EN' &");
                }
            }
        },
        else => {},
    }
}

fn wmListener(wm: *river.WindowManagerV1, event: river.WindowManagerV1.Event, ctx: *Context) void {
    switch (event) {
        .window => |ev| {
            const win = ctx.allocator.create(Window) catch return;
            const node = ev.id.getNode() catch return;
            ev.id.useSsd();
            win.* = .{ .wm_window = ev.id, .node = node, .tags = ctx.active_tags };
            ev.id.setListener(*Context, windowListener, ctx);
            ctx.windows.append(ctx.allocator, win) catch return;
            ctx.focused = win;
        },
        .output => |ev| {
            const out = ctx.allocator.create(Output) catch return;
            out.* = .{ .wm_output = ev.id };
            if (ctx.layer_shell) |ls| {
                if (ls.getOutput(ev.id)) |lo| {
                    out.layer_output = lo;
                    lo.setDefault();
                    lo.setListener(*Output, layerOutputListener, out);
                } else |_| {}
            }
            ev.id.setListener(*Output, outputListener, out);
            ctx.outputs.append(ctx.allocator, out) catch return;
        },
        .seat => |ev| {
            ctx.seat = ev.id;
            if (ctx.layer_shell) |ls| {
if (ls.getSeat(ev.id)) |lseat| {
lseat.setListener(*Context, layerSeatListener, ctx);
} else |_| {}
}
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
if (ctx.focused == w) ctx.focused = ctx.firstVisible();
ctx.allocator.destroy(w);
} else {
i += 1;
}
}
if (ctx.focused) |f| {
if (!ctx.isVisible(f)) ctx.focused = ctx.firstVisible();
} else {
ctx.focused = ctx.firstVisible();
}
if (ctx.seat) |seat| {
if (ctx.focused) |f| seat.focusWindow(f.wm_window);
}
ctx.exportBarState();
const full_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].width else 1920;
const full_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].height else 1200;
const out_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_w else 1920;
const out_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_h else 1152;
const gap: i32 = 8;
const border: i32 = 2;
var tiled_count: i32 = 0;
for (ctx.windows.items) |w| {
if (ctx.isVisible(w) and !w.floating and !w.fullscreen) tiled_count += 1;
}
var tiled_idx: i32 = 0;
for (ctx.windows.items) |win| {
if (!ctx.isVisible(win)) {
win.wm_window.hide();
continue;
}
win.wm_window.show();
if (win.fullscreen) {
win.wm_window.proposeDimensions(full_w, full_h);
} else if (win.floating) {
win.wm_window.proposeDimensions(win.float_w, win.float_h);
} else if (tiled_count == 1) {
win.wm_window.proposeDimensions(@max(1, out_w - gap * 2 - border * 2), @max(1, out_h - gap * 2 - border * 2));
} else {
const master_total_w: i32 = @intFromFloat(@as(f32, @floatFromInt(out_w)) * ctx.master_ratio);
if (tiled_idx == 0) {
const mw = master_total_w - gap - @divTrunc(gap, 2) - border * 2;
const mh = out_h - gap * 2 - border * 2;
win.wm_window.proposeDimensions(@max(1, mw), @max(1, mh));
} else {
const stack_count = tiled_count - 1;
const sw = (out_w - master_total_w) - gap - @divTrunc(gap, 2) - border * 2;
const sh = @divTrunc(out_h - gap * (stack_count + 1), stack_count) - border * 2;
win.wm_window.proposeDimensions(@max(1, sw), @max(1, sh));
}
tiled_idx += 1;
}
}
wm.manageFinish();
},
.render_start => {
const out_x: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_x else 0;
const out_y: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_y else 48;
const out_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_w else 1920;
const out_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_h else 1152;
const gap: i32 = 8;
const border: i32 = 2;
var tiled_count: i32 = 0;
for (ctx.windows.items) |w| {
if (ctx.isVisible(w) and !w.floating and !w.fullscreen) tiled_count += 1;
}
var tiled_idx: i32 = 0;
for (ctx.windows.items) |win| {
if (!ctx.isVisible(win)) continue;
const is_focused = (ctx.focused == win);
const b_width: i32 = if (win.fullscreen) 0 else border;
const r: u32 = if (is_focused) 0x47474747 else 0x2e2e2e2e;
const g: u32 = if (is_focused) 0x80808080 else 0x35353535;
const b: u32 = if (is_focused) 0x61616161 else 0x31313131;
win.wm_window.setBorders(.{ .top = true, .bottom = true, .left = true, .right = true }, b_width, r, g, b, 0xffffffff);
if (win.fullscreen) {
win.node.setPosition(0, 0);
} else if (win.floating) {
win.node.setPosition(win.float_x, win.float_y);
} else if (tiled_count == 1 or tiled_idx == 0) {
win.node.setPosition(out_x + gap + border, out_y + gap + border);
tiled_idx += 1;
} else {
const master_total_w: i32 = @intFromFloat(@as(f32, @floatFromInt(out_w)) * ctx.master_ratio);
const stack_idx = tiled_idx - 1;
const stack_count = tiled_count - 1;
const sx = out_x + master_total_w + @divTrunc(gap, 2) + border;
const slot_h = @divTrunc(out_h - gap, stack_count);
const sy = out_y + gap + (stack_idx * slot_h) + border;
win.node.setPosition(sx, sy);
tiled_idx += 1;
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
if (ctx.wm) |wm| wm.manageDirty();
break;
}
}
},
        .app_id => |ev| {
            if (ev.app_id) |aid| {
                const slice = std.mem.span(aid);
                if (std.mem.eql(u8, slice, "float-term")) {
                    for (ctx.windows.items) |w| {
                        if (w.wm_window == win) {
                            w.floating = true;
                            w.float_w = 1240;
                            w.float_h = 760;
                            const out_w: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_w else 1920;
                            const out_h: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_h else 1152;
                            const out_y: i32 = if (ctx.outputs.items.len > 0) ctx.outputs.items[0].usable_y else 48;
                            w.float_x = @divTrunc(out_w - w.float_w, 2);
                            w.float_y = out_y + @divTrunc(out_h - w.float_h, 2);
                            if (ctx.wm) |wm| wm.manageDirty();
                            break;
                        }
                    }
                }
            }
        },
.title => |ev| {
for (ctx.windows.items) |w| {
if (w.wm_window == win) {
if (ev.title) |t| {
const slice = std.mem.span(t);
const copy_len = @min(slice.len, w.title.len);
@memcpy(w.title[0..copy_len], slice[0..copy_len]);
w.title_len = copy_len;
} else {
w.title_len = 0;
}
ctx.exportBarState();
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
if (!out.has_layer_area) {
out.usable_x = 0;
out.usable_y = 0;
out.usable_w = dim.width;
out.usable_h = dim.height;
}
},
else => {},
}
}
fn layerOutputListener(_: *river.LayerShellOutputV1, event: river.LayerShellOutputV1.Event, out: *Output) void {
switch (event) {
.non_exclusive_area => |area| {
out.has_layer_area = true;
out.usable_x = area.x;
out.usable_y = area.y;
out.usable_w = area.width;
out.usable_h = area.height;
},
}
}
fn layerSeatListener(_: *river.LayerShellSeatV1, _: river.LayerShellSeatV1.Event, ctx: *Context) void {
if (ctx.wm) |wm| wm.manageDirty();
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
const super: river.SeatV1.Modifiers = .{ .mod4 = true };
const super_shift: river.SeatV1.Modifiers = .{ .mod4 = true, .shift = true };
const none: river.SeatV1.Modifiers = .{};
ctx.b_term = bindKey(xkb, seat, KEY_Return, super, ctx);
ctx.b_close = bindKey(xkb, seat, KEY_q, super, ctx);
ctx.b_reload = bindKey(xkb, seat, KEY_r, super_shift, ctx);
ctx.b_next = bindKey(xkb, seat, KEY_j, super, ctx);
ctx.b_prev = bindKey(xkb, seat, KEY_k, super, ctx);
ctx.b_zoom = bindKey(xkb, seat, KEY_z, super, ctx);
ctx.b_dec_ratio = bindKey(xkb, seat, KEY_h, super, ctx);
ctx.b_inc_ratio = bindKey(xkb, seat, KEY_l, super, ctx);
ctx.b_float = bindKey(xkb, seat, KEY_space, super, ctx);
ctx.b_full = bindKey(xkb, seat, KEY_f, super, ctx);
ctx.b_all_tags = bindKey(xkb, seat, KEY_0, super, ctx);
    ctx.b_btop = bindKey(xkb, seat, KEY_b, super, ctx);
    ctx.b_vsv = bindKey(xkb, seat, KEY_v, super_shift, ctx);
for (0..9) |idx| {
const sym: u32 = KEY_1 + @as(u32, @intCast(idx));
ctx.b_tag_focus[idx] = bindKey(xkb, seat, sym, super, ctx);
ctx.b_tag_move[idx] = bindKey(xkb, seat, sym, super_shift, ctx);
}
ctx.b_launcher = bindKey(xkb, seat, KEY_d, super, ctx);
ctx.b_clip = bindKey(xkb, seat, KEY_v, super, ctx);
ctx.b_pass = bindKey(xkb, seat, KEY_p, super, ctx);
ctx.b_shot = bindKey(xkb, seat, KEY_s, super, ctx);
ctx.b_shot_full = bindKey(xkb, seat, KEY_s, super_shift, ctx);
ctx.b_mpv = bindKey(xkb, seat, KEY_y, super, ctx);
    ctx.b_newsboat = bindKey(xkb, seat, KEY_n, super, ctx);
    ctx.b_tmux = bindKey(xkb, seat, KEY_t, super, ctx);
ctx.b_power = bindKey(xkb, seat, KEY_BackSpace, super_shift, ctx);
ctx.b_power_esc = bindKey(xkb, seat, KEY_Escape, super, ctx);
ctx.b_quit = bindKey(xkb, seat, KEY_e, super_shift, ctx);
    ctx.b_lock = bindKey(xkb, seat, KEY_l, super_shift, ctx);
ctx.b_vol_up = bindKey(xkb, seat, XF86_AudioRaiseVolume, none, ctx);
ctx.b_vol_down = bindKey(xkb, seat, XF86_AudioLowerVolume, none, ctx);
ctx.b_vol_mute = bindKey(xkb, seat, XF86_AudioMute, none, ctx);
ctx.b_mon_up = bindKey(xkb, seat, XF86_MonBrightnessUp, none, ctx);
ctx.b_mon_down = bindKey(xkb, seat, XF86_MonBrightnessDown, none, ctx);
ctx.b_kbd_up = bindKey(xkb, seat, XF86_KbdBrightnessUp, none, ctx);
ctx.b_kbd_down = bindKey(xkb, seat, XF86_KbdBrightnessDown, none, ctx);
ctx.b_lang_1 = bindKey(xkb, seat, KEY_Shift_L, .{ .mod1 = true }, ctx);
ctx.b_lang_2 = bindKey(xkb, seat, KEY_Alt_L, .{ .shift = true }, ctx);
ctx.b_lang_3 = bindKey(xkb, seat, KEY_Meta_L, .{ .shift = true }, ctx);
}
fn bindingListener(binding: *river.XkbBindingV1, event: river.XkbBindingV1.Event, ctx: *Context) void {
if (event != .pressed) return;
if (binding == ctx.b_term) {
Context.spawnSh("footclient &");
} else if (binding == ctx.b_close) {
if (ctx.focused) |f| f.wm_window.close();
} else if (binding == ctx.b_reload) {
Context.spawnSh("$HOME/.config/nullwm/autostart.sh && notify-send -t 1500 'nullwm' 'Config & scaling reloaded' &");
if (ctx.wm) |wm| wm.manageDirty();
} else if (binding == ctx.b_next or binding == ctx.b_prev) {
if (ctx.windows.items.len > 1) {
const len = ctx.windows.items.len;
for (ctx.windows.items, 0..) |w, idx| {
if (w == ctx.focused) {
const step: usize = if (binding == ctx.b_next) 1 else len - 1;
var next_idx = (idx + step) % len;
while (next_idx != idx) : (next_idx = (next_idx + step) % len) {
if (ctx.isVisible(ctx.windows.items[next_idx])) {
ctx.focused = ctx.windows.items[next_idx];
if (ctx.wm) |wm| wm.manageDirty();
break;
}
}
break;
}
}
}
} else if (binding == ctx.b_zoom) {
if (ctx.focused) |f| {
for (ctx.windows.items, 0..) |w, idx| {
if (w == f and idx > 0) {
_ = ctx.windows.orderedRemove(idx);
ctx.windows.insert(ctx.allocator, 0, f) catch {};
if (ctx.wm) |wm| wm.manageDirty();
break;
}
}
}
} else if (binding == ctx.b_dec_ratio) {
ctx.master_ratio = @max(0.20, ctx.master_ratio - 0.05);
if (ctx.wm) |wm| wm.manageDirty();
} else if (binding == ctx.b_inc_ratio) {
ctx.master_ratio = @min(0.80, ctx.master_ratio + 0.05);
if (ctx.wm) |wm| wm.manageDirty();
} else if (binding == ctx.b_float) {
if (ctx.focused) |f| {
f.floating = !f.floating;
if (ctx.wm) |wm| wm.manageDirty();
}
} else if (binding == ctx.b_full) {
if (ctx.focused) |f| {
f.fullscreen = !f.fullscreen;
if (ctx.wm) |wm| wm.manageDirty();
}
} else if (binding == ctx.b_all_tags) {
ctx.active_tags = 0x1ff;
if (ctx.wm) |wm| wm.manageDirty();
} else if (binding == ctx.b_launcher) {
Context.spawnSh("fuzzel &");
} else if (binding == ctx.b_clip) {
Context.spawnSh("cliphist list | fuzzel --dmenu --prompt='Clipboard > ' | cliphist decode | wl-copy &");
} else if (binding == ctx.b_pass) {
Context.spawnSh("$HOME/.local/bin/passmenu &");
} else if (binding == ctx.b_shot) {
Context.spawnSh("grim -g \"$(slurp -d -c '#478061ff' -b '#1b1f1d88')\" - | wl-copy && notify-send Screenshot Copied &");
} else if (binding == ctx.b_shot_full) {
Context.spawnSh("grim - | wl-copy && notify-send Screenshot 'Fullscreen copied' &");
    } else if (binding == ctx.b_btop) {
        Context.spawnSh("footclient --app-id=float-term btop &");
    } else if (binding == ctx.b_vsv) {
        Context.spawnSh("footclient --app-id=float-term sh -c \"sudo vsv; echo; read -r -p 'Press Enter...' _\" &");
    } else if (binding == ctx.b_tmux) {
        Context.spawnSh("$HOME/.local/bin/tmuxmenu &");
    } else if (binding == ctx.b_newsboat) {
        Context.spawnSh("footclient newsboat &");
} else if (binding == ctx.b_mpv) {
Context.spawnSh("notify-send -t 1500 mpv 'Playing clipboard URL...' && mpv \"$(wl-paste)\" &");
} else if (binding == ctx.b_power or binding == ctx.b_power_esc) {
Context.spawnSh("$HOME/.local/bin/powermenu &");
} else if (binding == ctx.b_quit) {
Context.spawnSh("pkill -x river &");
} else if (binding == ctx.b_vol_up) {
Context.spawnSh("amixer -c PCH sset Master 5%+ >/dev/null &");
} else if (binding == ctx.b_vol_down) {
Context.spawnSh("amixer -c PCH sset Master 5%- >/dev/null &");
} else if (binding == ctx.b_vol_mute) {
Context.spawnSh("amixer -c PCH sset Master toggle >/dev/null &");
} else if (binding == ctx.b_mon_up) {
Context.spawnSh("brightnessctl -d acpi_video0 set +5% >/dev/null &");
} else if (binding == ctx.b_mon_down) {
Context.spawnSh("brightnessctl -d acpi_video0 set 5%- >/dev/null &");
} else if (binding == ctx.b_kbd_up) {
Context.spawnSh("brightnessctl -d 'smc::kbd_backlight' set +10% >/dev/null &");
    } else if (binding == ctx.b_kbd_down) {
        Context.spawnSh("brightnessctl -d 'smc::kbd_backlight' set 10%- >/dev/null &");
    } else {
        for (0..9) |idx| {
            const mask: u32 = @as(u32, 1) << @intCast(idx);
            if (binding == ctx.b_tag_focus[idx]) {
                ctx.active_tags = mask;
                if (ctx.wm) |wm| wm.manageDirty();
                return;
            } else if (binding == ctx.b_tag_move[idx]) {
                if (ctx.focused) |f| {
                    f.tags = mask;
                    if (ctx.wm) |wm| wm.manageDirty();
                }
                return;
            }
        }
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

    writeFileC("/tmp/river_lang", "EN\n");
                    Context.spawnSh("notify-send -t 1000 'Layout' 'EN' &");
    Context.spawnSh("$HOME/.config/nullwm/autostart.sh &");

    while (display.dispatch() == .SUCCESS) {}
}
