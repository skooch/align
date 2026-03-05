const std = @import("std");
const config = @import("config.zig");
const glob = @import("glob.zig");
const checks = @import("checks.zig");
const output = @import("output.zig");

pub const CheckResult = checks.CheckResult;
pub const RunResult = output.RunResult;
pub const OutputFormat = output.OutputFormat;
pub const OutputOptions = output.OutputOptions;
pub const writeResults = output.writeResults;
pub const printResults = output.printResults;

pub fn evaluateWhen(when: ?[]const u8, vars: ?config.VarsMap) bool {
    const condition = when orelse return true;
    const v = vars orelse return false;

    if (std.mem.indexOfScalar(u8, condition, '=')) |eq_pos| {
        const var_name = condition[0..eq_pos];
        const expected = condition[eq_pos + 1 ..];
        const actual = v.get(var_name) orelse return false;
        return std.mem.eql(u8, actual, expected);
    }

    const val = v.get(condition) orelse return false;
    return val.len > 0;
}

pub fn evaluateRules(
    allocator: std.mem.Allocator,
    cfg: config.Config,
    base_dir: std.fs.Dir,
) !RunResult {
    var results: std.ArrayList(CheckResult) = .empty;
    var passed: usize = 0;
    var failed: usize = 0;

    for (cfg.rules) |rule| {
        if (!evaluateWhen(rule.when, cfg.vars)) continue;

        var matches = try glob.expandGlob(allocator, base_dir, rule.path);
        defer glob.freeResults(allocator, &matches);

        for (matches.items) |matched_path| {
            const result = try checks.evaluateSingleCheck(allocator, base_dir, matched_path, rule, cfg.vars);
            if (result.passed) {
                passed += 1;
            } else {
                failed += 1;
            }
            try results.append(allocator, result);
        }
    }

    const owned = try results.toOwnedSlice(allocator);

    return .{
        .results = owned,
        .total = passed + failed,
        .passed = passed,
        .failed = failed,
    };
}
