const std = @import("std");

pub const GlobError = error{
    EmptyPattern,
    OutOfMemory,
    AccessDenied,
    Unexpected,
};

/// Expand a glob pattern relative to a base directory.
/// Supports `*` as a wildcard matching a single directory component.
/// Returns a list of matched directory paths (relative to base_dir).
pub fn expandGlob(
    allocator: std.mem.Allocator,
    base_dir: std.fs.Dir,
    pattern: []const u8,
) GlobError!std.ArrayList([]const u8) {
    if (pattern.len == 0) return GlobError.EmptyPattern;

    var results: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (results.items) |path| allocator.free(path);
        results.deinit(allocator);
    }

    try expandSegments(allocator, base_dir, pattern, "", &results);
    return results;
}

fn expandSegments(
    allocator: std.mem.Allocator,
    dir: std.fs.Dir,
    remaining_pattern: []const u8,
    current_path: []const u8,
    results: *std.ArrayList([]const u8),
) GlobError!void {
    const segment, const rest = splitFirst(remaining_pattern);

    if (std.mem.eql(u8, segment, "*")) {
        // Wildcard: iterate subdirectories
        var iter = dir.iterateAssumeFirstIteration();
        while (iter.next() catch return) |entry| {
            if (entry.kind != .directory) continue;

            const child_path = joinPath(allocator, current_path, entry.name) catch
                return GlobError.OutOfMemory;

            if (rest) |remaining| {
                defer allocator.free(child_path);
                var child_dir = dir.openDir(entry.name, .{ .iterate = true }) catch continue;
                defer child_dir.close();
                try expandSegments(allocator, child_dir, remaining, child_path, results);
            } else {
                // This is the last segment — we have a match
                results.append(allocator, child_path) catch return GlobError.OutOfMemory;
            }
        }
    } else {
        // Literal segment: try to open directly
        const child_path = joinPath(allocator, current_path, segment) catch
            return GlobError.OutOfMemory;

        if (rest) |remaining| {
            defer allocator.free(child_path);
            var child_dir = dir.openDir(segment, .{ .iterate = true }) catch return;
            defer child_dir.close();
            try expandSegments(allocator, child_dir, remaining, child_path, results);
        } else {
            // Last segment — check if it exists as a directory
            var child_dir = dir.openDir(segment, .{}) catch {
                allocator.free(child_path);
                return;
            };
            child_dir.close();
            results.append(allocator, child_path) catch return GlobError.OutOfMemory;
        }
    }
}

/// Split a path on the first `/`, returning (first_segment, rest_or_null).
fn splitFirst(path: []const u8) struct { []const u8, ?[]const u8 } {
    if (std.mem.indexOfScalar(u8, path, '/')) |idx| {
        return .{ path[0..idx], if (idx + 1 < path.len) path[idx + 1 ..] else null };
    }
    return .{ path, null };
}

fn joinPath(allocator: std.mem.Allocator, base: []const u8, name: []const u8) ![]const u8 {
    if (base.len == 0) {
        return allocator.dupe(u8, name);
    }
    return std.fmt.allocPrint(allocator, "{s}/{s}", .{ base, name });
}

pub fn freeResults(allocator: std.mem.Allocator, results: *std.ArrayList([]const u8)) void {
    for (results.items) |path| allocator.free(path);
    results.deinit(allocator);
}
