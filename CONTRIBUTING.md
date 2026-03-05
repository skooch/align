# Contributing to align

## Prerequisites

- **Zig 0.15.2** — install via [mise](https://mise.jdx.dev/), [zigup](https://github.com/marler182/zigup), or [ziglang.org/download](https://ziglang.org/download/)

```sh
# via mise (recommended)
mise use zig@0.15.2

# verify
zig version  # should print 0.15.2
```

## Setup

```sh
git clone https://github.com/skooch/align-internal.git
cd align
zig build test      # run tests — also fetches dependencies
zig build run -- -h # run locally
```

No other setup needed. Zig handles dependency fetching automatically on first build.

## Development Workflow

```sh
zig build test              # run unit tests
zig build integration-test  # run CLI integration tests
zig build run -- -c my.toml # run with a config
zig fmt src/ build.zig      # format code
```

### Install locally

Build an optimized binary and install it to your PATH:

```sh
zig build -Doptimize=ReleaseSafe -p ~/.local
# installs to ~/.local/bin/align
```

Ensure `~/.local/bin` is on your `$PATH`. To uninstall, just `rm ~/.local/bin/align`.

### Cross-compilation check

After changing dependencies or build logic, verify at least one non-native target:

```sh
zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSafe
```

## Project Structure

```
src/
  main.zig          CLI entry point, arg parsing
  root.zig          Library re-exports + test discovery
  config.zig        Config/Rule/CheckType/FormatType, TOML parsing
  glob.zig          Glob expansion (segment-based, * wildcard)
  formats.zig       FieldResult, JSON/TOML/YAML field resolvers
  checks.zig        Check evaluation (file + field checks)
  output.zig        Result formatting (text + JSON)
  rules.zig         Orchestration (evaluateRules)
  *_test.zig        Tests (one per module)
tests/fixtures/     Integration test fixtures (passing/ and failing/ scenarios)
docs/               User-facing documentation
.github/workflows/  CI and release pipelines
```

## Writing Tests

Tests live in separate `*_test.zig` files alongside the module they test. All test files are imported through `root.zig`.

```zig
// src/mymodule_test.zig
const std = @import("std");
const mymodule = @import("mymodule.zig");

test "describe what is being tested" {
    const allocator = std.testing.allocator; // detects memory leaks
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    // ...
}
```

To add a new test file, import it in [src/root.zig](src/root.zig):

```zig
test {
    // ...existing imports...
    _ = @import("mymodule_test.zig");
}
```

## Code Style

- Format with `zig fmt` before committing
- `camelCase` for functions/variables, `PascalCase` for types, `snake_case` for filenames
- Minimal comments — only where logic isn't self-evident
- No unnecessary abstractions or wrapper types
- Keep error handling simple: `try` to propagate, handle at boundaries

## Commit Conventions

This project uses [conventional commits](https://www.conventionalcommits.org/) for automatic changelog generation:

```
feat: add YAML format support
fix: handle empty config file gracefully
docs: update check types reference
chore: update zig-toml dependency
```

## Documentation

When adding or changing user-facing features:

- Update [README.md](README.md) and [docs/Home.md](docs/Home.md) for CLI changes
- Update [docs/Check-Types.md](docs/Check-Types.md) for new check types
- Update [docs/Examples.md](docs/Examples.md) for new config patterns
- Update [docs/Configuration.md](docs/Configuration.md) for config format changes
