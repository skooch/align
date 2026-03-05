pub const config = @import("config.zig");
pub const glob = @import("glob.zig");
pub const formats = @import("formats.zig");
pub const checks = @import("checks.zig");
pub const output = @import("output.zig");
pub const rules = @import("rules.zig");

pub const Config = config.Config;
pub const Rule = config.Rule;
pub const VarsMap = config.VarsMap;
pub const CheckType = config.CheckType;
pub const ParseResult = config.ParseResult;
pub const parseConfig = config.parseConfig;
pub const evaluateRules = rules.evaluateRules;
pub const printResults = rules.printResults;
pub const writeResults = rules.writeResults;
pub const OutputFormat = rules.OutputFormat;
pub const OutputOptions = rules.OutputOptions;

test {
    _ = config;
    _ = glob;
    _ = formats;
    _ = checks;
    _ = output;
    _ = rules;
    _ = @import("config_test.zig");
    _ = @import("glob_test.zig");
    _ = @import("checks_test.zig");
}
