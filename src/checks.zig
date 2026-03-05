const std = @import("std");
const config = @import("config.zig");
const formats = @import("formats.zig");

pub const CheckResult = struct {
    rule_name: []const u8,
    path: []const u8,
    passed: bool,
    message: []const u8,
};

pub fn evaluateSingleCheck(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
    vars: ?config.VarsMap,
) !CheckResult {
    return switch (rule.check) {
        .file_exists => checkFileExists(allocator, base_dir, matched_path, rule),
        .file_not_exists => checkFileNotExists(allocator, base_dir, matched_path, rule),
        .file_contains => checkFileContains(allocator, base_dir, matched_path, rule, vars, false),
        .file_not_contains => checkFileContains(allocator, base_dir, matched_path, rule, vars, true),
        .field_exists => checkFieldExists(allocator, base_dir, matched_path, rule, false),
        .field_not_exists => checkFieldExists(allocator, base_dir, matched_path, rule, true),
        .field_contains => checkFieldContains(allocator, base_dir, matched_path, rule, vars, false),
        .field_not_contains => checkFieldContains(allocator, base_dir, matched_path, rule, vars, true),
    };
}

pub fn resolveValue(
    allocator: std.mem.Allocator,
    raw_value: []const u8,
    vars: ?config.VarsMap,
    base_dir: std.fs.Dir,
) ![]const u8 {
    if (std.mem.startsWith(u8, raw_value, "var:")) {
        const var_name = raw_value[4..];
        if (vars) |v| {
            if (v.get(var_name)) |val| {
                return resolveValue(allocator, val, null, base_dir);
            }
        }
        return try std.fmt.allocPrint(allocator, "undefined variable: {s}", .{var_name});
    }

    if (std.mem.startsWith(u8, raw_value, "env:")) {
        const env_name = raw_value[4..];
        return std.process.getEnvVarOwned(allocator, env_name) catch {
            return try std.fmt.allocPrint(allocator, "undefined environment variable: {s}", .{env_name});
        };
    }

    if (std.mem.startsWith(u8, raw_value, "file:")) {
        const file_path = raw_value[5..];
        const file = base_dir.openFile(file_path, .{}) catch {
            return try std.fmt.allocPrint(allocator, "could not open reference file: {s}", .{file_path});
        };
        defer file.close();
        const content = file.readToEndAlloc(allocator, 1024 * 1024) catch {
            return try std.fmt.allocPrint(allocator, "could not read reference file: {s}", .{file_path});
        };
        defer allocator.free(content);
        return try allocator.dupe(u8, std.mem.trim(u8, content, &std.ascii.whitespace));
    }

    return try allocator.dupe(u8, raw_value);
}

// --- File checks ---

fn checkFileExists(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
) !CheckResult {
    const file_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ matched_path, rule.expect });
    defer allocator.free(file_path);

    const exists = fileExists(base_dir, file_path);

    return .{
        .rule_name = rule.name,
        .path = try allocator.dupe(u8, matched_path),
        .passed = exists,
        .message = if (exists)
            try std.fmt.allocPrint(allocator, "{s} exists", .{rule.expect})
        else
            try std.fmt.allocPrint(allocator, "{s} not found", .{rule.expect}),
    };
}

fn checkFileNotExists(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
) !CheckResult {
    const file_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ matched_path, rule.expect });
    defer allocator.free(file_path);

    const exists = fileExists(base_dir, file_path);

    return .{
        .rule_name = rule.name,
        .path = try allocator.dupe(u8, matched_path),
        .passed = !exists,
        .message = if (!exists)
            try std.fmt.allocPrint(allocator, "{s} correctly absent", .{rule.expect})
        else
            try std.fmt.allocPrint(allocator, "{s} exists (should not)", .{rule.expect}),
    };
}

fn checkFileContains(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
    vars: ?config.VarsMap,
    invert: bool,
) !CheckResult {
    const raw_pattern = rule.pattern orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, if (invert) "file_not_contains rule missing 'pattern' field" else "file_contains rule missing 'pattern' field"),
        };
    };

    const pattern = try resolveValue(allocator, raw_pattern, vars, base_dir);
    defer allocator.free(pattern);

    const file_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ matched_path, rule.expect });
    defer allocator.free(file_path);

    const file = base_dir.openFile(file_path, .{}) catch {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try std.fmt.allocPrint(allocator, "{s} not found", .{rule.expect}),
        };
    };
    defer file.close();

    const contents = file.readToEndAlloc(allocator, 10 * 1024 * 1024) catch {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try std.fmt.allocPrint(allocator, "could not read {s}", .{rule.expect}),
        };
    };
    defer allocator.free(contents);

    const match_pos = std.mem.indexOf(u8, contents, pattern);
    const found = match_pos != null;
    const passed = if (invert) !found else found;

    return .{
        .rule_name = rule.name,
        .path = try allocator.dupe(u8, matched_path),
        .passed = passed,
        .message = if (found)
            try std.fmt.allocPrint(allocator, "{s}:{d} contains \"{s}\"", .{ rule.expect, findLineNumber(contents, match_pos.?), pattern })
        else
            try std.fmt.allocPrint(allocator, "{s} does not contain \"{s}\"", .{ rule.expect, pattern }),
    };
}

// --- Structured field checks ---

fn readFieldFile(allocator: std.mem.Allocator, base_dir: std.fs.Dir, matched_path: []const u8, expect: []const u8) ![]const u8 {
    const file_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ matched_path, expect });
    defer allocator.free(file_path);

    const file = base_dir.openFile(file_path, .{}) catch return error.FileNotFound;
    defer file.close();

    return file.readToEndAlloc(allocator, 10 * 1024 * 1024) catch return error.ReadFailed;
}

fn checkFieldExists(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
    invert: bool,
) !CheckResult {
    const format = rule.format orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, "field check missing 'format' field"),
        };
    };

    const field_path = rule.field orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, "field check missing 'field' field"),
        };
    };

    const contents = readFieldFile(allocator, base_dir, matched_path, rule.expect) catch |err| {
        const msg = if (err == error.FileNotFound)
            try std.fmt.allocPrint(allocator, "{s} not found", .{rule.expect})
        else
            try std.fmt.allocPrint(allocator, "could not read {s}", .{rule.expect});
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = msg,
        };
    };
    defer allocator.free(contents);

    const result = formats.resolveField(allocator, contents, format, field_path);
    defer result.deinit(allocator);

    if (result.parse_error) |parse_err| {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try std.fmt.allocPrint(allocator, "{s} is {s}", .{ rule.expect, parse_err }),
        };
    }

    const passed = if (invert) !result.found else result.found;

    return .{
        .rule_name = rule.name,
        .path = try allocator.dupe(u8, matched_path),
        .passed = passed,
        .message = if (result.found)
            try std.fmt.allocPrint(allocator, "{s} has field \"{s}\"", .{ rule.expect, field_path })
        else
            try std.fmt.allocPrint(allocator, "{s} missing field \"{s}\"", .{ rule.expect, field_path }),
    };
}

fn checkFieldContains(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    matched_path: []const u8,
    rule: config.Rule,
    vars: ?config.VarsMap,
    invert: bool,
) !CheckResult {
    const format = rule.format orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, "field check missing 'format' field"),
        };
    };

    const field_path = rule.field orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, "field check missing 'field' field"),
        };
    };

    const raw_pattern = rule.pattern orelse {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try allocator.dupe(u8, "field_contains check missing 'pattern' field"),
        };
    };

    const pattern = try resolveValue(allocator, raw_pattern, vars, base_dir);
    defer allocator.free(pattern);

    const contents = readFieldFile(allocator, base_dir, matched_path, rule.expect) catch |err| {
        const msg = if (err == error.FileNotFound)
            try std.fmt.allocPrint(allocator, "{s} not found", .{rule.expect})
        else
            try std.fmt.allocPrint(allocator, "could not read {s}", .{rule.expect});
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = msg,
        };
    };
    defer allocator.free(contents);

    const result = formats.resolveField(allocator, contents, format, field_path);
    defer result.deinit(allocator);

    if (result.parse_error) |parse_err| {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try std.fmt.allocPrint(allocator, "{s} is {s}", .{ rule.expect, parse_err }),
        };
    }

    if (!result.found) {
        return .{
            .rule_name = rule.name,
            .path = try allocator.dupe(u8, matched_path),
            .passed = false,
            .message = try std.fmt.allocPrint(allocator, "{s} missing field \"{s}\"", .{ rule.expect, field_path }),
        };
    }

    const value_str = result.value_str orelse "<unknown>";
    const found = std.mem.indexOf(u8, value_str, pattern) != null;
    const passed = if (invert) !found else found;

    return .{
        .rule_name = rule.name,
        .path = try allocator.dupe(u8, matched_path),
        .passed = passed,
        .message = if (passed)
            if (found)
                try std.fmt.allocPrint(allocator, "{s}.{s} contains \"{s}\"", .{ rule.expect, field_path, pattern })
            else
                try std.fmt.allocPrint(allocator, "{s}.{s} does not contain \"{s}\"", .{ rule.expect, field_path, pattern })
        else if (found)
            try std.fmt.allocPrint(allocator, "{s}.{s} contains \"{s}\" (found \"{s}\")", .{ rule.expect, field_path, pattern, value_str })
        else
            try std.fmt.allocPrint(allocator, "{s}.{s} does not contain \"{s}\" (found \"{s}\")", .{ rule.expect, field_path, pattern, value_str }),
    };
}

fn findLineNumber(contents: []const u8, pos: usize) usize {
    var line: usize = 1;
    for (contents[0..pos]) |c| {
        if (c == '\n') line += 1;
    }
    return line;
}

fn fileExists(dir: std.fs.Dir, path: []const u8) bool {
    const file = dir.openFile(path, .{}) catch return false;
    file.close();
    return true;
}
