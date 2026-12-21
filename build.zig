const std = @import("std");
const Scanner = @import("wayland").Scanner;

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const scanner = Scanner.create(b, .{});
    scanner.addCustomProtocol(b.path("protocol/river-window-management-v1.xml"));
    scanner.addCustomProtocol(b.path("protocol/river-xkb-bindings-v1.xml"));
    scanner.addCustomProtocol(b.path("protocol/river-layer-shell-v1.xml"));
    scanner.addCustomProtocol(b.path("protocol/river-xkb-config-v1.xml"));
    scanner.addCustomProtocol(b.path("protocol/river-input-management-v1.xml"));

    scanner.generate("wl_seat", 8);
    scanner.generate("river_window_manager_v1", 1);
    scanner.generate("river_xkb_bindings_v1", 1);
    scanner.generate("river_layer_shell_v1", 1);
    scanner.generate("river_xkb_config_v1", 1);
    scanner.generate("river_input_manager_v1", 1);

    const wayland_mod = b.createModule(.{
        .root_source_file = scanner.result,
        .target = target,
        .optimize = optimize,
    });

    const exe = b.addExecutable(.{
        .name = "nullwm",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    exe.root_module.addImport("wayland", wayland_mod);
    exe.root_module.linkSystemLibrary("wayland-client", .{});
    exe.root_module.linkSystemLibrary("xkbcommon", .{});

    b.installArtifact(exe);
}
