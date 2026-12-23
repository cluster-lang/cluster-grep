> [!NOTE]
> This project is under active development. New features will continue to be added over time, and it is ready for testing and use.

# cluster-grep

A zero-dependency, pure-Cluster fast code search, regex, and replace CLI (`ripgrep` alternative), compiled to standalone native binaries for Linux, Windows, and macOS.

## Features
- **Boyer-Moore-Horspool & Pointer Engine:** Reads files into reusable heap `ptr` buffers (`fopen`/`fread`) with BMH bad-character skip tables for fixed strings.
- **Advanced Regex Engine:** Supports `^`, `$`, `.`, `*`, `+`, `?`, lazy `*?`/`+?`/`??`, counted `{m}`/`{m,n}`/`{m,}` quantifiers, `[...]`/`[^...]`, `\d`, `\w`, `\s`, `\b`, and `(a|b)` alternation.
- **Multi-Pattern & Search-and-Replace:** `-e <pat>` (repeatable), `-f <patterns.txt>`, `-r <replacement>` (`$0` = full match), and `--write` for in-place replacement.
- **Smart Filtering & Language Types:** `-t <type>` / `-T <type>` (`--type-list`: `cl`, `rust`, `py`, `js`, `ts`, `c`, `cpp`, `go`, `sql`, `md`, `json`, `yaml`, `toml`, `html`, `css`, `sh`), `-g <glob>`, `--max-filesize <N|K|M>`, `.gitignore` + `.git`/`node_modules`/`target` skipping, and `-u`/`-uu`/`-uuu`.
- **Smart-Case & Rich Output:** `-S/--smart-case`, `-i`, `-s`, `-w`, `-v`, `-m <max>`, `--heading`, `-A`/`-B`/`-C` context, `-o`, `-c`, `-l`, `-q`, `--sort path`, `--json`, `--stats`, `--files`, ANSI color, and `stdin` pipe support.
- **Multi-OS Zero-Dependency Binaries:** Prebuilt in `bin/` for Linux (`cluster-grep`), Windows (`cluster-grep.exe`), and macOS ARM64 (`cluster-grep-macos-arm64`).

## Quick Start
```bash
# Smart-case multi-pattern search in Cluster files
./bin/cluster-grep -S -t cl -e "fn " -e "TODO" src/

# Regex with counted quantifier + in-place replacement
./bin/cluster-grep -r "2027-01-01" --write "\d{4}-\d{2}-\d{2}" notes.txt

# Headless JSONL search with stats
./bin/cluster-grep --json --stats "^fn \w+" src/
```

## Build & Test
```bash
./build_all.sh
bash tests/run_all.sh
```
