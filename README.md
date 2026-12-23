> [!NOTE]
> This project is under active development. New features will continue to be added over time, and it is ready for testing and use.

# cluster-grep

A zero-dependency, pure-Cluster fast code and regex search CLI (`ripgrep` alternative), compiled to standalone native binaries for Linux, Windows, and macOS.

## Features
- **Zero-Copy Pointer Engine:** Reads files into reusable heap `ptr` buffers (`fopen`/`fread`) for fast literal and regex scanning.
- **Regex & Fixed-String Search:** Supports `^`, `$`, `.`, `*`, `+`, `?`, `[...]` / `[^...]`, `\d`, `\w`, `\s`, `\b`, `(a|b)` alternation, `-F` fixed-string fast path, `-i` case-insensitive, and `-w` whole-word matching.
- **Smart Filtering:** Automatically skips `.gitignore` patterns, `.git`/`node_modules`/`target`/`__pycache__`, hidden files, and binary files (with `--no-ignore`, `--hidden`, `-a/--text`, and `-g/--glob` overrides).
- **Rich Output:** `-n` line numbers, `-c` counts, `-l` filenames, `-o` only-matching, `-A`/`-B`/`-C` context lines, `--json` JSONL records, `--stats`, `--files`, ANSI color highlighting, and `stdin` pipe support.
- **Multi-OS Zero-Dependency Binaries:** Prebuilt in `bin/` for Linux (`cluster-grep`), Windows (`cluster-grep.exe`), and macOS ARM64 (`cluster-grep-macos-arm64`).

## Quick Start
```bash
# Recursive search in current directory (respects .gitignore)
./bin/cluster-grep "fn main"

# Regex + glob filter + JSON output
./bin/cluster-grep "^fn \w+" -g "*.cl" --json

# Case-insensitive with 2 lines of context
./bin/cluster-grep -i -C 2 "error" src/
```

## Build & Test
```bash
./build_all.sh
bash tests/run_all.sh
```
