const std = @import("std");
const config = @import("config.zig");

fn findRule(rules: []const config.Rule, name: []const u8) ?config.Rule {
    for (rules) |rule| {
        if (std.mem.eql(u8, rule.name, name)) return rule;
    }
    return null;
}

test "parse file_exists rule" {
    const input =
        \\["services/*"."package.json"]
        \\name = "must-have-package-json"
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(1, result.config.rules.len);
    const rule = findRule(result.config.rules, "must-have-package-json") orelse return error.TestExpectedEqual;
    try std.testing.expectEqual(config.CheckType.file_exists, rule.check);
    try std.testing.expectEqualStrings("package.json", rule.expect);
    try std.testing.expectEqualStrings("services/*", rule.path);
    try std.testing.expectEqual(null, rule.pattern);
}

test "parse file_contains rule with pattern" {
    const input =
        \\["services/*"."tsconfig.json"]
        \\name = "tsconfig-extends-base"
        \\check = "file_contains"
        \\pattern = "extends"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = findRule(result.config.rules, "tsconfig-extends-base") orelse return error.TestExpectedEqual;
    try std.testing.expectEqual(config.CheckType.file_contains, rule.check);
    try std.testing.expectEqualStrings("extends", rule.pattern.?);
    try std.testing.expectEqualStrings("tsconfig.json", rule.expect);
    try std.testing.expectEqualStrings("services/*", rule.path);
}

test "parse multiple rules under same path" {
    const input =
        \\["services/*"."package.json"]
        \\name = "must-have-package-json"
        \\check = "file_exists"
        \\
        \\["services/*".no-env-files]
        \\check = "file_not_exists"
        \\expect = ".env"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(2, result.config.rules.len);

    const rule1 = findRule(result.config.rules, "must-have-package-json") orelse return error.TestExpectedEqual;
    try std.testing.expectEqualStrings("package.json", rule1.expect);
    try std.testing.expectEqualStrings("services/*", rule1.path);

    const rule2 = findRule(result.config.rules, "no-env-files") orelse return error.TestExpectedEqual;
    try std.testing.expectEqualStrings(".env", rule2.expect);
    try std.testing.expectEqualStrings("services/*", rule2.path);
}

test "parse rules under different paths" {
    const input =
        \\["services/*"."package.json"]
        \\name = "must-have-package-json"
        \\check = "file_exists"
        \\
        \\["packages/*"."README.md"]
        \\name = "must-have-readme"
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(2, result.config.rules.len);

    const rule1 = findRule(result.config.rules, "must-have-package-json") orelse return error.TestExpectedEqual;
    try std.testing.expectEqualStrings("services/*", rule1.path);

    const rule2 = findRule(result.config.rules, "must-have-readme") orelse return error.TestExpectedEqual;
    try std.testing.expectEqualStrings("packages/*", rule2.path);
}

test "parse nested path segments" {
    const input =
        \\["infra/*"."subinfra/*"."README.md"]
        \\name = "must-have-readme"
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(1, result.config.rules.len);
    const rule = result.config.rules[0];
    try std.testing.expectEqualStrings("infra/*/subinfra/*", rule.path);
    try std.testing.expectEqualStrings("README.md", rule.expect);
}

test "parse field_exists rule with format and field" {
    const input =
        \\["services/*"."package.json"]
        \\name = "must-have-engines"
        \\check = "field_exists"
        \\format = "json"
        \\field = "engines"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqual(config.CheckType.field_exists, rule.check);
    try std.testing.expectEqual(config.FormatType.json, rule.format.?);
    try std.testing.expectEqualStrings("engines", rule.field.?);
    try std.testing.expectEqualStrings("package.json", rule.expect);
}

test "parse field_contains rule with dot-notation field" {
    const input =
        \\["services/*"."package.json"]
        \\name = "node-version"
        \\check = "field_contains"
        \\format = "json"
        \\field = "engines.node"
        \\pattern = "18"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqual(config.CheckType.field_contains, rule.check);
    try std.testing.expectEqualStrings("engines.node", rule.field.?);
    try std.testing.expectEqualStrings("18", rule.pattern.?);
}

test "parse config with vars section" {
    const input =
        \\[vars]
        \\node_version = ">=18"
        \\required_license = "MIT"
        \\
        \\["services/*"."package.json"]
        \\name = "rule1"
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expect(result.config.vars != null);
    const vars = result.config.vars.?;
    try std.testing.expectEqualStrings(">=18", vars.get("node_version").?);
    try std.testing.expectEqualStrings("MIT", vars.get("required_license").?);
}

test "parse config without vars section" {
    const input =
        \\["services/*"."package.json"]
        \\name = "rule1"
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(null, result.config.vars);
}

test "parse field_exists rule with yaml format" {
    const input =
        \\["services/*"."config.yaml"]
        \\name = "must-have-name"
        \\check = "field_exists"
        \\format = "yaml"
        \\field = "name"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqual(config.FormatType.yaml, rule.format.?);
}

test "parse field_exists rule with toml format" {
    const input =
        \\["services/*"."config.toml"]
        \\name = "must-have-name"
        \\check = "field_exists"
        \\format = "toml"
        \\field = "name"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqual(config.FormatType.toml, rule.format.?);
}

test "parse file_not_contains rule" {
    const input =
        \\["services/*"."src/index.ts"]
        \\name = "no-console-logs"
        \\check = "file_not_contains"
        \\pattern = "console.log"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqual(config.CheckType.file_not_contains, rule.check);
    try std.testing.expectEqualStrings("console.log", rule.pattern.?);
    try std.testing.expectEqualStrings("src/index.ts", rule.expect);
}

test "rule with explicit expect uses table key as name" {
    const input =
        \\["services/*".must-have-engines]
        \\check = "field_exists"
        \\expect = "package.json"
        \\format = "json"
        \\field = "engines"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqualStrings("must-have-engines", rule.name);
    try std.testing.expectEqualStrings("package.json", rule.expect);
    try std.testing.expectEqualStrings("services/*", rule.path);
}

test "single segment table path uses dot for path" {
    const input =
        \\["package.json"]
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqualStrings(".", rule.path);
    try std.testing.expectEqualStrings("package.json", rule.expect);
    try std.testing.expectEqualStrings("package.json", rule.name);
}

test "empty config produces no rules" {
    const input = "";
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(0, result.config.rules.len);
    try std.testing.expectEqual(null, result.config.vars);
}

test "vars only config produces no rules" {
    const input =
        \\[vars]
        \\key = "value"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqual(0, result.config.rules.len);
    try std.testing.expect(result.config.vars != null);
}

test "parse rule with when condition" {
    const input =
        \\["services/*".strict-engines]
        \\check = "field_exists"
        \\expect = "package.json"
        \\format = "json"
        \\field = "engines"
        \\when = "ci"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqualStrings("ci", rule.when.?);
}

test "parse rule with when equality condition" {
    const input =
        \\["services/*".prod-check]
        \\check = "file_exists"
        \\expect = "package.json"
        \\when = "mode=production"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    const rule = result.config.rules[0];
    try std.testing.expectEqualStrings("mode=production", rule.when.?);
}

test "default name from last segment when no name field" {
    const input =
        \\["services/*"."package.json"]
        \\check = "file_exists"
    ;
    var result = try config.parseConfig(std.testing.allocator, input);
    defer result.deinit();

    try std.testing.expectEqualStrings("package.json", result.config.rules[0].name);
}
