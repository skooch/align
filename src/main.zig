const std = @import("std");
const align_lib = @import("align");
const build_options = @import("build_options");

const usage =
    \\Usage: align [COMMAND] [OPTIONS]
    \\
    \\Scan a monorepo for structural misalignment.
    \\
    \\Commands:
    \\  init                   Generate a starter align.toml
    \\
    \\Options:
    \\  -c, --config <PATH>    Config file path (default: align.toml)
    \\  -f, --format <FORMAT>  Output format: text, json (default: text)
    \\  -q, --quiet            Only show failures and summary
    \\  -V, --version          Show version
    \\  -h, --help             Show this help message
    \\
;

const init_template =
    \\# align.toml — monorepo structural alignment rules
    \\# Docs: https://github.com/skooch/align-internal/blob/main/docs/Configuration.md
    \\
    \\# [vars]
    \\# node_version = ">=18"
    \\
    \\# Every service must have a package.json
    \\# ["services/*"."package.json"]
    \\# check = "file_exists"
    \\
    \\# No .env files committed
    \\# ["services/*".no-env-files]
    \\# check = "file_not_exists"
    \\# expect = ".env"
    \\
;

pub fn main() !void {
    var gpa: std.heap.GeneralPurposeAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var config_path: []const u8 = "align.toml";
    var output_options: align_lib.OutputOptions = .{};
    var run_init = false;

    var args = try std.process.argsWithAllocator(allocator);
    defer args.deinit();
    _ = args.next(); // skip argv[0]

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            std.debug.print(usage, .{});
            return;
        } else if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-V")) {
            std.debug.print("align {s}\n", .{build_options.version});
            return;
        } else if (std.mem.eql(u8, arg, "init")) {
            run_init = true;
        } else if (std.mem.eql(u8, arg, "--config") or std.mem.eql(u8, arg, "-c")) {
            config_path = args.next() orelse {
                std.debug.print("Error: --config requires a value\n", .{});
                std.process.exit(1);
            };
        } else if (std.mem.eql(u8, arg, "--format") or std.mem.eql(u8, arg, "-f")) {
            const val = args.next() orelse {
                std.debug.print("Error: --format requires a value\n", .{});
                std.process.exit(1);
            };
            if (std.mem.eql(u8, val, "text")) {
                output_options.format = .text;
            } else if (std.mem.eql(u8, val, "json")) {
                output_options.format = .json;
            } else {
                std.debug.print("Error: unknown format \"{s}\" (expected: text, json)\n", .{val});
                std.process.exit(1);
            }
        } else if (std.mem.eql(u8, arg, "--quiet") or std.mem.eql(u8, arg, "-q")) {
            output_options.quiet = true;
        } else {
            std.debug.print("Error: unknown option \"{s}\"\n", .{arg});
            std.debug.print(usage, .{});
            std.process.exit(1);
        }
    }

    if (run_init) {
        return initConfig(config_path);
    }

    const cwd = std.fs.cwd();

    const config_file = cwd.openFile(config_path, .{}) catch |err| {
        std.debug.print("Error: could not open {s}: {}\n", .{ config_path, err });
        std.process.exit(1);
    };
    defer config_file.close();

    const content = config_file.readToEndAlloc(allocator, 1024 * 1024) catch |err| {
        std.debug.print("Error: could not read {s}: {}\n", .{ config_path, err });
        std.process.exit(1);
    };
    defer allocator.free(content);

    var parsed = align_lib.parseConfig(allocator, content) catch |err| {
        std.debug.print("Error: failed to parse {s}: {}\n", .{ config_path, err });
        std.process.exit(1);
    };
    defer parsed.deinit();

    const results = try align_lib.evaluateRules(allocator, parsed.config, cwd);
    defer {
        for (results.results) |r| {
            allocator.free(r.path);
            allocator.free(r.message);
        }
        allocator.free(results.results);
    }

    align_lib.writeResults(allocator, results, output_options);

    if (results.failed > 0) {
        std.process.exit(1);
    }
}

fn initConfig(path: []const u8) void {
    const cwd = std.fs.cwd();

    // Check if file already exists
    if (cwd.openFile(path, .{})) |file| {
        file.close();
        std.debug.print("Error: {s} already exists\n", .{path});
        std.process.exit(1);
    } else |_| {}

    const file = cwd.createFile(path, .{}) catch |err| {
        std.debug.print("Error: could not create {s}: {}\n", .{ path, err });
        std.process.exit(1);
    };
    defer file.close();

    file.writeAll(init_template) catch |err| {
        std.debug.print("Error: could not write {s}: {}\n", .{ path, err });
        std.process.exit(1);
    };

    std.debug.print("Created {s}\n", .{path});
}
