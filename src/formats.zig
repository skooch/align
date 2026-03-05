const std = @import("std");
const toml = @import("toml");
const yaml = @import("yaml");
const config = @import("config.zig");

pub const FieldResult = struct {
    found: bool,
    value_str: ?[]const u8 = null,
    parse_error: ?[]const u8 = null,

    pub fn deinit(self: FieldResult, allocator: std.mem.Allocator) void {
        if (self.value_str) |s| allocator.free(s);
        if (self.parse_error) |s| allocator.free(s);
    }
};

pub fn resolveField(allocator: std.mem.Allocator, contents: []const u8, format: config.FormatType, field_path: []const u8) FieldResult {
    return switch (format) {
        .json => resolveJsonField(allocator, contents, field_path),
        .toml => resolveTomlField(allocator, contents, field_path),
        .yaml => resolveYamlField(allocator, contents, field_path),
    };
}

// --- JSON ---

fn resolveJsonField(allocator: std.mem.Allocator, contents: []const u8, field_path: []const u8) FieldResult {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, contents, .{}) catch {
        return .{ .found = false, .parse_error = std.fmt.allocPrint(allocator, "not valid JSON", .{}) catch null };
    };
    defer parsed.deinit();

    const field_value = resolveJsonPath(parsed.value, field_path) orelse
        return .{ .found = false };

    return .{
        .found = true,
        .value_str = jsonValueToString(allocator, field_value) catch null,
    };
}

fn resolveJsonPath(value: std.json.Value, field_path: []const u8) ?std.json.Value {
    var current = value;
    var remaining = field_path;

    while (remaining.len > 0) {
        if (current != .object) return null;

        const dot_idx = std.mem.indexOfScalar(u8, remaining, '.');
        const key = if (dot_idx) |idx| remaining[0..idx] else remaining;
        remaining = if (dot_idx) |idx| remaining[idx + 1 ..] else "";

        current = current.object.get(key) orelse return null;
    }

    return current;
}

fn jsonValueToString(allocator: std.mem.Allocator, value: std.json.Value) ![]const u8 {
    return switch (value) {
        .string => |s| try allocator.dupe(u8, s),
        .integer => |i| try std.fmt.allocPrint(allocator, "{}", .{i}),
        .float => |f| try std.fmt.allocPrint(allocator, "{d}", .{f}),
        .bool => |b| try allocator.dupe(u8, if (b) "true" else "false"),
        .null => try allocator.dupe(u8, "null"),
        .number_string => |s| try allocator.dupe(u8, s),
        .array, .object => try allocator.dupe(u8, "<complex value>"),
    };
}

// --- TOML ---

fn resolveTomlField(allocator: std.mem.Allocator, contents: []const u8, field_path: []const u8) FieldResult {
    var parser = toml.Parser(toml.Table).init(allocator);
    defer parser.deinit();
    var parsed = parser.parseString(contents) catch {
        return .{ .found = false, .parse_error = std.fmt.allocPrint(allocator, "not valid TOML", .{}) catch null };
    };
    defer parsed.deinit();

    const field_value = resolveTomlPath(parsed.value, field_path) orelse
        return .{ .found = false };

    return .{
        .found = true,
        .value_str = tomlValueToString(allocator, field_value) catch null,
    };
}

fn resolveTomlPath(table: toml.Table, field_path: []const u8) ?toml.Value {
    var remaining = field_path;
    var current_table = table;

    while (remaining.len > 0) {
        const dot_idx = std.mem.indexOfScalar(u8, remaining, '.');
        const key = if (dot_idx) |idx| remaining[0..idx] else remaining;
        remaining = if (dot_idx) |idx| remaining[idx + 1 ..] else "";

        const val = current_table.get(key) orelse return null;

        if (remaining.len == 0) return val;

        switch (val) {
            .table => |t| current_table = t.*,
            else => return null,
        }
    }

    return null;
}

fn tomlValueToString(allocator: std.mem.Allocator, value: toml.Value) ![]const u8 {
    return switch (value) {
        .string => |s| try allocator.dupe(u8, s),
        .integer => |i| try std.fmt.allocPrint(allocator, "{}", .{i}),
        .float => |f| try std.fmt.allocPrint(allocator, "{d}", .{f}),
        .boolean => |b| try allocator.dupe(u8, if (b) "true" else "false"),
        .array, .table => try allocator.dupe(u8, "<complex value>"),
        .date => |d| try std.fmt.allocPrint(allocator, "{}-{:0>2}-{:0>2}", .{ d.year, d.month, d.day }),
        .time => |t| try std.fmt.allocPrint(allocator, "{:0>2}:{:0>2}:{:0>2}", .{ t.hour, t.minute, t.second }),
        .datetime => |dt| try std.fmt.allocPrint(allocator, "{}-{:0>2}-{:0>2}T{:0>2}:{:0>2}:{:0>2}", .{ dt.date.year, dt.date.month, dt.date.day, dt.time.hour, dt.time.minute, dt.time.second }),
    };
}

// --- YAML ---

fn resolveYamlField(allocator: std.mem.Allocator, contents: []const u8, field_path: []const u8) FieldResult {
    var yml: yaml.Yaml = .{ .source = contents };
    yml.load(allocator) catch {
        return .{ .found = false, .parse_error = std.fmt.allocPrint(allocator, "not valid YAML", .{}) catch null };
    };
    defer yml.deinit(allocator);

    if (yml.docs.items.len == 0) return .{ .found = false };

    const field_value = resolveYamlPath(yml.docs.items[0], field_path) orelse
        return .{ .found = false };

    return .{
        .found = true,
        .value_str = yamlValueToString(allocator, field_value) catch null,
    };
}

fn resolveYamlPath(value: yaml.Yaml.Value, field_path: []const u8) ?yaml.Yaml.Value {
    var current = value;
    var remaining = field_path;

    while (remaining.len > 0) {
        const map = current.asMap() orelse return null;

        const dot_idx = std.mem.indexOfScalar(u8, remaining, '.');
        const key = if (dot_idx) |idx| remaining[0..idx] else remaining;
        remaining = if (dot_idx) |idx| remaining[idx + 1 ..] else "";

        current = map.get(key) orelse return null;
    }

    return current;
}

fn yamlValueToString(allocator: std.mem.Allocator, value: yaml.Yaml.Value) ![]const u8 {
    return switch (value) {
        .scalar => |s| try allocator.dupe(u8, s),
        .boolean => |b| try allocator.dupe(u8, if (b) "true" else "false"),
        .empty => try allocator.dupe(u8, "null"),
        .list, .map => try allocator.dupe(u8, "<complex value>"),
    };
}
