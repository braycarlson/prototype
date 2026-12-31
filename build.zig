const std = @import("std");

const assert = std.debug.assert;

const Artifact = struct {
    name: []const u8,
    root: []const u8,
};

const Context = struct {
    builder: *std.Build,
    filters: []const []const u8,
    optimize: std.lang.Optimize,
    steps: Steps,
    target: std.Build.ResolvedTarget,
};

const Steps = struct {
    check: *std.Build.Step,
    continuous_integration: *std.Build.Step,
    run: *std.Build.Step,
    test_all: *std.Build.Step,
    test_format: *std.Build.Step,
    test_unit: *std.Build.Step,
    test_windows: *std.Build.Step,
};

const artifact_main: Artifact = .{ .name = "prototype", .root = "src/main.zig" };
const artifact_unit_tests: Artifact = .{ .name = "unit_tests", .root = "src/unit_tests.zig" };

const artifact_windows_tests: Artifact = .{
    .name = "windows_tests",
    .root = "src/windows_tests.zig",
};

const format_paths = [_][]const u8{ "build.zig", "src" };

const supported_target: std.Target.Query = .{
    .cpu_arch = .x86_64,
    .os_tag = .windows,
    .abi = .gnu,
};

comptime {
    assert(format_paths.len == 2);
    assert(supported_target.os_tag.? == .windows);
}

pub fn build(builder: *std.Build) void {
    assert(builder.graph.host.result.ptrBitWidth() == 64);

    const filters = builder.option(
        []const []const u8,
        "test-filter",
        "Skip tests that do not match any filter",
    ) orelse &.{};

    const target = builder.standardTargetOptions(.{ .whitelist = null, .default_target = .{} });

    const windows = if (target.result.os.tag == .windows)
        target
    else
        builder.resolveTargetQuery(supported_target);

    const context = Context{
        .builder = builder,
        .filters = filters,
        .optimize = builder.standardOptimizeOption(.{ .preferred_optimize_mode = null }),
        .steps = steps_declare(builder),
        .target = windows,
    };

    add_format(&context);
    add_run(&context);
    add_unit_tests(&context);
    add_windows_tests(&context);

    context.steps.continuous_integration.dependOn(context.steps.check);
    context.steps.continuous_integration.dependOn(context.steps.test_all);
}

fn steps_declare(builder: *std.Build) Steps {
    assert(builder.graph.host.result.ptrBitWidth() == 64);

    const result = Steps{
        .check = builder.step("check", "Compile every artifact without running it"),
        .continuous_integration = builder.step("ci", "Run every check and test"),
        .run = builder.step("run", "Build and run the application"),
        .test_all = builder.step("test", "Run every test suite and the format check"),
        .test_format = builder.step("test:fmt", "Check that every source file is formatted"),
        .test_unit = builder.step("test:unit", "Run the unit tests and the tidy check"),
        .test_windows = builder.step("test:windows", "Run the Windows tests on a Windows host"),
    };

    assert(result.check != result.test_all);
    assert(result.test_unit != result.test_windows);

    return result;
}

fn module(
    context: *const Context,
    target: std.Build.ResolvedTarget,
    artifact: *const Artifact,
) *std.Build.Module {
    assert(target.result.ptrBitWidth() == 64);
    assert(std.mem.startsWith(u8, artifact.root, "src/"));
    assert(std.mem.endsWith(u8, artifact.root, ".zig"));

    const builder = context.builder;

    const nimble = builder.dependency("nimble", .{
        .target = target,
        .optimize = context.optimize,
    });

    const result = builder.createModule(.{
        .root_source_file = builder.path(artifact.root),
        .target = target,
        .optimize = context.optimize,
        .link_libc = true,
    });

    result.addImport("nimble", nimble.module("nimble"));

    return result;
}

fn executable(context: *const Context) *std.Build.Step.Compile {
    assert(context.target.result.os.tag == .windows);
    assert(artifact_main.name.len > 0);

    const builder = context.builder;

    const dependency = builder.dependency("dvui", .{
        .target = context.target,
        .optimize = context.optimize,
        .backend = .dx11,
    });

    const result = builder.addExecutable(.{
        .name = artifact_main.name,
        .root_module = module(context, context.target, &artifact_main),
    });

    const dvui = dependency.module("dvui_dx11");

    dvui.addImport("dvui_app", result.root_module);
    result.root_module.addImport("dvui", dvui);
    result.subsystem = .windows;

    return result;
}

fn tests(
    context: *const Context,
    target: std.Build.ResolvedTarget,
    artifact: *const Artifact,
) *std.Build.Step.Compile {
    assert(target.result.ptrBitWidth() == 64);
    assert(context.filters.len < 64);
    assert(std.mem.endsWith(u8, artifact.root, "_tests.zig"));

    return context.builder.addTest(.{
        .name = artifact.name,
        .root_module = module(context, target, artifact),
        .filters = context.filters,
    });
}

fn add_format(context: *const Context) void {
    assert(format_paths.len > 0);
    assert(context.steps.test_format != context.steps.test_all);

    const format = context.builder.addFmt(.{
        .paths = context.builder.pathList(&format_paths),
        .check = true,
    });

    context.steps.test_format.dependOn(&format.step);
    context.steps.test_all.dependOn(&format.step);
}

fn add_run(context: *const Context) void {
    assert(context.steps.run != context.steps.check);
    assert(artifact_main.root.len > 0);

    const main = executable(context);
    const run = context.builder.addRunArtifact(main);

    context.builder.installArtifact(main);
    run.step.dependOn(context.builder.getInstallStep());

    context.steps.check.dependOn(&main.step);
    context.steps.run.dependOn(&run.step);
}

fn add_unit_tests(context: *const Context) void {
    assert(context.steps.test_unit != context.steps.test_all);
    assert(artifact_unit_tests.root.len > 0);

    const suite = tests(context, context.builder.graph.host, &artifact_unit_tests);
    const run = context.builder.addRunArtifact(suite);

    run.setCwd(context.builder.path("."));
    run.has_side_effects = true;

    context.steps.check.dependOn(&suite.step);
    context.steps.test_unit.dependOn(&run.step);
    context.steps.test_all.dependOn(&run.step);
}

fn add_windows_tests(context: *const Context) void {
    assert(context.target.result.os.tag == .windows);
    assert(artifact_windows_tests.root.len > 0);

    const suite = tests(context, context.target, &artifact_windows_tests);

    context.steps.check.dependOn(&suite.step);

    if (context.builder.graph.host.result.os.tag != .windows) return;

    const run = context.builder.addRunArtifact(suite);

    run.setCwd(context.builder.path("."));
    run.has_side_effects = true;

    context.steps.test_windows.dependOn(&run.step);
    context.steps.test_all.dependOn(&run.step);
}
