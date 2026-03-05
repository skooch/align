const std = @import("std");
const glob = @import("glob.zig");

test "literal path matches existing directory" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makeDir("services") catch unreachable;

    var results = try glob.expandGlob(allocator, tmp.dir, "services");
    defer glob.freeResults(allocator, &results);

    try std.testing.expectEqual(1, results.items.len);
    try std.testing.expectEqualStrings("services", results.items[0]);
}

test "wildcard matches subdirectories" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makeDir("services") catch unreachable;
    var services = tmp.dir.openDir("services", .{}) catch unreachable;
    defer services.close();
    services.makeDir("api") catch unreachable;
    services.makeDir("web") catch unreachable;
    services.makeDir("auth") catch unreachable;

    var results = try glob.expandGlob(allocator, tmp.dir, "services/*");
    defer glob.freeResults(allocator, &results);

    try std.testing.expectEqual(3, results.items.len);

    std.mem.sort([]const u8, results.items, {}, struct {
        fn f(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.f);

    try std.testing.expectEqualStrings("services/api", results.items[0]);
    try std.testing.expectEqualStrings("services/auth", results.items[1]);
    try std.testing.expectEqualStrings("services/web", results.items[2]);
}

test "wildcard skips files" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makeDir("services") catch unreachable;
    var services = tmp.dir.openDir("services", .{}) catch unreachable;
    defer services.close();
    services.makeDir("api") catch unreachable;
    const f = services.createFile("README.md", .{}) catch unreachable;
    f.close();

    var results = try glob.expandGlob(allocator, tmp.dir, "services/*");
    defer glob.freeResults(allocator, &results);

    try std.testing.expectEqual(1, results.items.len);
    try std.testing.expectEqualStrings("services/api", results.items[0]);
}

test "nonexistent path returns empty" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var results = try glob.expandGlob(allocator, tmp.dir, "nonexistent/*");
    defer glob.freeResults(allocator, &results);

    try std.testing.expectEqual(0, results.items.len);
}

test "nested wildcard" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    tmp.dir.makePath("packages/foo/apps/frontend") catch unreachable;
    tmp.dir.makePath("packages/bar/apps/backend") catch unreachable;
    tmp.dir.makePath("packages/bar/apps/worker") catch unreachable;

    var results = try glob.expandGlob(allocator, tmp.dir, "packages/*/apps/*");
    defer glob.freeResults(allocator, &results);

    try std.testing.expectEqual(3, results.items.len);

    std.mem.sort([]const u8, results.items, {}, struct {
        fn f(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.f);

    try std.testing.expectEqualStrings("packages/bar/apps/backend", results.items[0]);
    try std.testing.expectEqualStrings("packages/bar/apps/worker", results.items[1]);
    try std.testing.expectEqualStrings("packages/foo/apps/frontend", results.items[2]);
}

test "empty pattern returns error" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const result = glob.expandGlob(allocator, tmp.dir, "");
    try std.testing.expectError(glob.GlobError.EmptyPattern, result);
}
