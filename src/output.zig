const std = @import("std");
const checks = @import("checks.zig");

pub const RunResult = struct {
    results: []const checks.CheckResult,
    total: usize,
    passed: usize,
    failed: usize,
};

pub const OutputFormat = enum { text, json };

pub const OutputOptions = struct {
    format: OutputFormat = .text,
    quiet: bool = false,
};

pub fn writeResults(allocator: std.mem.Allocator, run_result: RunResult, options: OutputOptions) void {
    switch (options.format) {
        .text => writeTextResults(run_result, options.quiet),
        .json => writeJsonResults(allocator, run_result, options.quiet),
    }
}

pub fn printResults(run_result: RunResult) void {
    writeTextResults(run_result, false);
}

fn writeTextResults(run_result: RunResult, quiet: bool) void {
    var stdout_buffer: [4096]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buffer);
    const stdout = &stdout_writer.interface;

    for (run_result.results) |r| {
        if (quiet and r.passed) continue;
        const status: []const u8 = if (r.passed) "PASS" else "FAIL";
        stdout.print("{s}  {s}  {s}  {s}\n", .{
            status,
            r.rule_name,
            r.path,
            r.message,
        }) catch continue;
    }

    stdout.print("\nResults: {} passed, {} failed, {} total\n", .{
        run_result.passed,
        run_result.failed,
        run_result.total,
    }) catch return;
    stdout.flush() catch return;
}

const JsonResultEntry = struct {
    status: []const u8,
    rule: []const u8,
    path: []const u8,
    message: []const u8,
};

const JsonOutput = struct {
    version: u32 = 1,
    passed: usize,
    failed: usize,
    total: usize,
    results: []const JsonResultEntry,
};

fn writeJsonResults(allocator: std.mem.Allocator, run_result: RunResult, quiet: bool) void {
    var entries: std.ArrayList(JsonResultEntry) = .empty;
    defer entries.deinit(allocator);

    for (run_result.results) |r| {
        if (quiet and r.passed) continue;
        entries.append(allocator, .{
            .status = if (r.passed) "PASS" else "FAIL",
            .rule = r.rule_name,
            .path = r.path,
            .message = r.message,
        }) catch return;
    }

    const output_val = JsonOutput{
        .passed = run_result.passed,
        .failed = run_result.failed,
        .total = run_result.total,
        .results = entries.items,
    };

    const json_str = std.json.Stringify.valueAlloc(allocator, output_val, .{ .whitespace = .indent_2 }) catch return;
    defer allocator.free(json_str);

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buffer);
    const stdout = &stdout_writer.interface;
    stdout.print("{s}\n", .{json_str}) catch return;
    stdout.flush() catch return;
}
