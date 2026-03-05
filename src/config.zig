const std = @import("std");
const toml = @import("toml");

pub const CheckType = enum {
    file_exists,
    file_not_exists,
    file_contains,
    file_not_contains,
    field_exists,
    field_not_exists,
    field_contains,
    field_not_contains,
};

pub const FormatType = enum {
    json,
    yaml,
    toml,
};

pub const VarsMap = std.StringHashMap([]const u8);

pub const Rule = struct {
    name: []const u8,
    path: []const u8,
    check: CheckType,
    expect: []const u8,
    format: ?FormatType = null,
    field: ?[]const u8 = null,
    pattern: ?[]const u8 = null,
    when: ?[]const u8 = null,
};

pub const Config = struct {
    vars: ?VarsMap,
    rules: []const Rule,
};

pub const ParseResult = struct {
    config: Config,
    _parsed: toml.Parsed(toml.Table),
    _allocator: std.mem.Allocator,

    pub fn deinit(self: *ParseResult) void {
        for (self.config.rules) |rule| {
            self._allocator.free(rule.path);
        }
        self._allocator.free(self.config.rules);
        if (self.config.vars) |*v| {
            @constCast(v).deinit();
        }
        self._parsed.deinit();
    }
};

pub fn parseConfig(allocator: std.mem.Allocator, input: []const u8) !ParseResult {
    var parser = toml.Parser(toml.Table).init(allocator);
    defer parser.deinit();
    const parsed = try parser.parseString(input);

    var vars: ?VarsMap = null;
    if (parsed.value.get("vars")) |val| {
        switch (val) {
            .table => |vars_table| {
                vars = VarsMap.init(allocator);
                var vit = vars_table.iterator();
                while (vit.next()) |entry| {
                    switch (entry.value_ptr.*) {
                        .string => |s| try vars.?.put(entry.key_ptr.*, s),
                        else => {},
                    }
                }
            },
            else => {},
        }
    }

    var rules_list: std.ArrayList(Rule) = .empty;
    var segments: std.ArrayList([]const u8) = .empty;
    defer segments.deinit(allocator);

    var it = parsed.value.iterator();
    while (it.next()) |entry| {
        if (std.mem.eql(u8, entry.key_ptr.*, "vars")) continue;
        switch (entry.value_ptr.*) {
            .table => |subtable| {
                try segments.append(allocator, entry.key_ptr.*);
                if (isRuleTable(subtable)) {
                    try extractRule(allocator, subtable, &segments, &rules_list);
                } else {
                    try walkTable(allocator, subtable, &segments, &rules_list);
                }
                _ = segments.pop();
            },
            else => {},
        }
    }

    return .{
        .config = .{
            .vars = vars,
            .rules = try rules_list.toOwnedSlice(allocator),
        },
        ._parsed = parsed,
        ._allocator = allocator,
    };
}

fn walkTable(
    allocator: std.mem.Allocator,
    table: *const toml.Table,
    segments: *std.ArrayList([]const u8),
    rules: *std.ArrayList(Rule),
) !void {
    var it = table.iterator();
    while (it.next()) |entry| {
        switch (entry.value_ptr.*) {
            .table => |subtable| {
                try segments.append(allocator, entry.key_ptr.*);
                if (isRuleTable(subtable)) {
                    try extractRule(allocator, subtable, segments, rules);
                } else {
                    try walkTable(allocator, subtable, segments, rules);
                }
                _ = segments.pop();
            },
            else => {},
        }
    }
}

fn isRuleTable(table: *const toml.Table) bool {
    if (table.get("check")) |val| {
        return val == .string;
    }
    return false;
}

fn extractRule(
    allocator: std.mem.Allocator,
    table: *const toml.Table,
    segments: *const std.ArrayList([]const u8),
    rules: *std.ArrayList(Rule),
) !void {
    const n = segments.items.len;
    if (n == 0) return;

    const explicit_expect = getString(table, "expect");

    const path = if (n > 1)
        try std.mem.join(allocator, "/", segments.items[0 .. n - 1])
    else
        try allocator.dupe(u8, ".");

    const expect = explicit_expect orelse segments.items[n - 1];
    const name = getString(table, "name") orelse segments.items[n - 1];
    const check_str = getString(table, "check") orelse return;
    const check = stringToCheckType(check_str) orelse return;

    try rules.append(allocator, .{
        .name = name,
        .path = path,
        .check = check,
        .expect = expect,
        .format = if (getString(table, "format")) |f| stringToFormatType(f) else null,
        .field = getString(table, "field"),
        .pattern = getString(table, "pattern"),
        .when = getString(table, "when"),
    });
}

fn getString(table: *const toml.Table, key: []const u8) ?[]const u8 {
    if (table.get(key)) |val| {
        return switch (val) {
            .string => |s| s,
            else => null,
        };
    }
    return null;
}

fn stringToCheckType(s: []const u8) ?CheckType {
    const map = std.StaticStringMap(CheckType).initComptime(.{
        .{ "file_exists", .file_exists },
        .{ "file_not_exists", .file_not_exists },
        .{ "file_contains", .file_contains },
        .{ "file_not_contains", .file_not_contains },
        .{ "field_exists", .field_exists },
        .{ "field_not_exists", .field_not_exists },
        .{ "field_contains", .field_contains },
        .{ "field_not_contains", .field_not_contains },
    });
    return map.get(s);
}

fn stringToFormatType(s: []const u8) ?FormatType {
    const map = std.StaticStringMap(FormatType).initComptime(.{
        .{ "json", .json },
        .{ "yaml", .yaml },
        .{ "toml", .toml },
    });
    return map.get(s);
}
