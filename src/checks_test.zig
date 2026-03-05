const std = @import("std");
const config = @import("config.zig");
const checks = @import("checks.zig");
const rules = @import("rules.zig");

fn freeCheckResult(allocator: std.mem.Allocator, result: checks.CheckResult) void {
    allocator.free(result.path);
    allocator.free(result.message);
}

fn createTestFile(dir: std.fs.Dir, path: []const u8, contents: []const u8) void {
    const f = dir.createFile(path, .{}) catch unreachable;
    f.writeAll(contents) catch unreachable;
    f.close();
}

// --- File check tests ---

test "file_exists passes when file present" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_exists, .expect = "package.json" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "file_exists fails when file absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_exists, .expect = "package.json" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "file_not_exists passes when file absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_not_exists, .expect = ".env" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "file_not_exists fails when file present" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile(".env", .{}) catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_not_exists, .expect = ".env" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "file_contains passes when pattern found" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("tsconfig.json", .{}) catch unreachable;
    f.writeAll("{\"extends\": \"../tsconfig.base.json\"}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_contains, .expect = "tsconfig.json", .pattern = "extends" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "file_contains fails when pattern not found" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("tsconfig.json", .{}) catch unreachable;
    f.writeAll("{\"compilerOptions\": {}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_contains, .expect = "tsconfig.json", .pattern = "extends" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "file_contains fails when pattern field missing" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_contains, .expect = "tsconfig.json" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
    try std.testing.expectEqualStrings("file_contains rule missing 'pattern' field", result.message);
}

test "file_not_contains passes when pattern absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("index.ts", .{}) catch unreachable;
    f.writeAll("export default {};") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_not_contains, .expect = "index.ts", .pattern = "console.log" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "file_not_contains fails when pattern present" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("index.ts", .{}) catch unreachable;
    f.writeAll("console.log('debug');") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_not_contains, .expect = "index.ts", .pattern = "console.log" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "file_contains message includes line number" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("index.ts", .{}) catch unreachable;
    f.writeAll("line1\nline2\nconsole.log('debug');\nline4\n") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .file_contains, .expect = "index.ts", .pattern = "console.log" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
    try std.testing.expectEqualStrings("index.ts:3 contains \"console.log\"", result.message);
}

test "field_contains failure shows actual value" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=16.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
    try std.testing.expectEqualStrings("package.json.engines.node does not contain \"18\" (found \">=16.0.0\")", result.message);
}

// --- JSON field check tests ---

test "field_exists passes for top-level field" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_exists, .expect = "package.json", .format = .json, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "field_exists passes for nested dot-notation path" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_exists, .expect = "package.json", .format = .json, .field = "engines.node" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "field_exists fails when field missing" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"name\": \"test\"}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_exists, .expect = "package.json", .format = .json, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "field_exists fails when format missing" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_exists, .expect = "package.json", .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
    try std.testing.expectEqualStrings("field check missing 'format' field", result.message);
}

test "field_not_exists passes when field absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"name\": \"test\"}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_not_exists, .expect = "package.json", .format = .json, .field = "private" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "field_not_exists fails when field present" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"private\": true}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_not_exists, .expect = "package.json", .format = .json, .field = "private" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "field_contains passes when value contains pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "field_contains fails when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=16.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "field_not_contains passes when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_not_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "16" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

// --- Value resolution tests ---

test "var: resolution in pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
    f.close();

    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("node_version", "18");

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "var:node_version" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, vars_map);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "env: resolution in pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "env:HOME" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    // HOME won't be in the engines.node value, so this should fail
    try std.testing.expect(!result.passed);
}

test "env: undefined variable produces error message" {
    const allocator = std.testing.allocator;
    const resolved = try checks.resolveValue(allocator, "env:ALIGN_TEST_NONEXISTENT_VAR_12345", null, std.fs.cwd());
    defer allocator.free(resolved);
    try std.testing.expectEqualStrings("undefined environment variable: ALIGN_TEST_NONEXISTENT_VAR_12345", resolved);
}

test "var: chains to env: resolution" {
    const allocator = std.testing.allocator;

    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("my_home", "env:HOME");

    const resolved = try checks.resolveValue(allocator, "var:my_home", vars_map, std.fs.cwd());
    defer allocator.free(resolved);

    // Should resolve to actual HOME value, not the literal "env:HOME"
    try std.testing.expect(!std.mem.eql(u8, resolved, "env:HOME"));
    try std.testing.expect(resolved.len > 0);
}

test "file: resolution in pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const nv = tmp.dir.createFile(".node-version", .{}) catch unreachable;
    nv.writeAll("18\n") catch unreachable;
    nv.close();

    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    const f = svc.createFile("package.json", .{}) catch unreachable;
    f.writeAll("{\"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
    f.close();

    const rule: config.Rule = .{ .name = "test-rule", .path = "svc", .check = .field_contains, .expect = "package.json", .format = .json, .field = "engines.node", .pattern = "file:.node-version" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

// --- When condition tests ---

test "evaluateWhen: no condition always passes" {
    try std.testing.expect(rules.evaluateWhen(null, null));
}

test "evaluateWhen: var exists and non-empty passes" {
    const allocator = std.testing.allocator;
    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("ci", "true");
    try std.testing.expect(rules.evaluateWhen("ci", vars_map));
}

test "evaluateWhen: var missing fails" {
    const allocator = std.testing.allocator;
    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try std.testing.expect(!rules.evaluateWhen("ci", vars_map));
}

test "evaluateWhen: no vars fails" {
    try std.testing.expect(!rules.evaluateWhen("ci", null));
}

test "evaluateWhen: equality match passes" {
    const allocator = std.testing.allocator;
    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("mode", "production");
    try std.testing.expect(rules.evaluateWhen("mode=production", vars_map));
}

test "evaluateWhen: equality mismatch fails" {
    const allocator = std.testing.allocator;
    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("mode", "development");
    try std.testing.expect(!rules.evaluateWhen("mode=production", vars_map));
}

test "evaluateWhen: empty var value fails truthy check" {
    const allocator = std.testing.allocator;
    var vars_map = std.StringHashMap([]const u8).init(allocator);
    defer vars_map.deinit();
    try vars_map.put("ci", "");
    try std.testing.expect(!rules.evaluateWhen("ci", vars_map));
}

// --- Integration test ---

test "integration: monorepo with field checks and var references" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makePath("services/api") catch unreachable;
    {
        var dir = tmp.dir.openDir("services/api", .{}) catch unreachable;
        defer dir.close();
        var f = dir.createFile("package.json", .{}) catch unreachable;
        f.writeAll("{\"name\": \"api\", \"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
        f.close();
        f = dir.createFile("tsconfig.json", .{}) catch unreachable;
        f.writeAll("{\"extends\": \"../../tsconfig.base.json\"}") catch unreachable;
        f.close();
    }

    tmp.dir.makePath("services/auth") catch unreachable;
    {
        var dir = tmp.dir.openDir("services/auth", .{}) catch unreachable;
        defer dir.close();
        var f = dir.createFile("package.json", .{}) catch unreachable;
        f.writeAll("{\"name\": \"auth\"}") catch unreachable;
        f.close();
        f = dir.createFile(".env", .{}) catch unreachable;
        f.writeAll("SECRET=abc") catch unreachable;
        f.close();
    }

    tmp.dir.makePath("services/web") catch unreachable;
    {
        var dir = tmp.dir.openDir("services/web", .{}) catch unreachable;
        defer dir.close();
        var f = dir.createFile("package.json", .{}) catch unreachable;
        f.writeAll("{\"name\": \"web\", \"engines\": {\"node\": \">=18.0.0\"}}") catch unreachable;
        f.close();
        f = dir.createFile("tsconfig.json", .{}) catch unreachable;
        f.writeAll("{\"compilerOptions\": {}}") catch unreachable;
        f.close();
    }

    const toml_input =
        \\["services/*"."package.json"]
        \\name = "must-have-package-json"
        \\check = "file_exists"
        \\
        \\["services/*".no-env-files]
        \\check = "file_not_exists"
        \\expect = ".env"
        \\
        \\["services/*"."tsconfig.json"]
        \\name = "tsconfig-extends-base"
        \\check = "file_contains"
        \\pattern = "extends"
        \\
        \\["services/*".must-have-engines]
        \\check = "field_exists"
        \\expect = "package.json"
        \\format = "json"
        \\field = "engines"
    ;
    var parsed = try config.parseConfig(allocator, toml_input);
    defer parsed.deinit();

    const run_result = try rules.evaluateRules(allocator, parsed.config, tmp.dir);
    defer {
        for (run_result.results) |r| {
            allocator.free(r.path);
            allocator.free(r.message);
        }
        const items_ptr: [*]checks.CheckResult = @constCast(run_result.results.ptr);
        allocator.free(items_ptr[0..run_result.total]);
    }

    try std.testing.expectEqual(12, run_result.total);
    try std.testing.expectEqual(8, run_result.passed);
    try std.testing.expectEqual(4, run_result.failed);
}

// --- TOML field check tests ---

test "toml field_exists passes for top-level field" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\[engines]
        \\node = ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.toml", .format = .toml, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "toml field_exists passes for nested dot-notation path" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\[engines]
        \\node = ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.toml", .format = .toml, .field = "engines.node" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "toml field_exists fails when field missing" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\name = "test"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.toml", .format = .toml, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "toml field_not_exists passes when field absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\name = "test"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_not_exists, .expect = "config.toml", .format = .toml, .field = "private" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "toml field_contains passes when value contains pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\[engines]
        \\node = ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_contains, .expect = "config.toml", .format = .toml, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "toml field_contains fails when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\[engines]
        \\node = ">=16.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_contains, .expect = "config.toml", .format = .toml, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "toml field_not_contains passes when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.toml",
        \\[engines]
        \\node = ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_not_contains, .expect = "config.toml", .format = .toml, .field = "engines.node", .pattern = "16" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

// --- YAML field check tests ---

test "yaml field_exists passes for top-level field" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\engines:
        \\  node: ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.yaml", .format = .yaml, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "yaml field_exists passes for nested dot-notation path" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\engines:
        \\  node: ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.yaml", .format = .yaml, .field = "engines.node" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "yaml field_exists fails when field missing" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\name: test
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_exists, .expect = "config.yaml", .format = .yaml, .field = "engines" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "yaml field_not_exists passes when field absent" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\name: test
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_not_exists, .expect = "config.yaml", .format = .yaml, .field = "private" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "yaml field_contains passes when value contains pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\engines:
        \\  node: ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_contains, .expect = "config.yaml", .format = .yaml, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}

test "yaml field_contains fails when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\engines:
        \\  node: ">=16.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_contains, .expect = "config.yaml", .format = .yaml, .field = "engines.node", .pattern = "18" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(!result.passed);
}

test "yaml field_not_contains passes when value does not contain pattern" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    tmp.dir.makeDir("svc") catch unreachable;
    var svc = tmp.dir.openDir("svc", .{}) catch unreachable;
    defer svc.close();
    createTestFile(svc, "config.yaml",
        \\engines:
        \\  node: ">=18.0.0"
    );

    const rule: config.Rule = .{ .name = "test", .path = "svc", .check = .field_not_contains, .expect = "config.yaml", .format = .yaml, .field = "engines.node", .pattern = "16" };
    const result = try checks.evaluateSingleCheck(allocator, tmp.dir, "svc", rule, null);
    defer freeCheckResult(allocator, result);
    try std.testing.expect(result.passed);
}
