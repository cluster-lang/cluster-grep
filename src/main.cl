// CLI Entry Point for cluster-grep (Zero-Dependency Pure-Cluster Ripgrep Alternative).

import std.sysutil
import std.strings
import std.compress
import src.grep_engine

fn print_usage():
    put "cluster-grep 1.2.0 - Zero-Dependency Pure-Cluster Fast Code Search (rg-compatible)"
    put ""
    put "USAGE:"
    put "  cluster-grep [OPTIONS] <PATTERN> [PATH...]"
    put "  cluster-grep [OPTIONS] -e <PAT1> [-e <PAT2>...] [PATH...]"
    put "  cluster-grep --files [PATH...] [-t <type>] [-g <glob>]"
    put ""
    put "OPTIONS:"
    put "  -e, --regexp <PAT>          Add search pattern (repeatable)"
    put "  -f, --file <FILE>           Read patterns (one per line) from file"
    put "  -r, --replace <TEXT>        Replace matches ($0 = full match, $1..$9 = captures)"
    put "  --write                     Apply -r replacement in-place to matched files"
    put "  -i, --ignore-case           Case-insensitive search"
    put "  -s, --case-sensitive        Case-sensitive search (overrides -i / -S)"
    put "  -S, --smart-case            Case-insensitive if pattern has no uppercase"
    put "  -F, --fixed-strings         Treat pattern(s) as literal strings (BMH fast path)"
    put "  -w, --word-regexp           Match whole words only"
    put "  -v, --invert-match          Select non-matching lines"
    put "  -U, --multiline             Enable multiline matching across \\n"
    put "  -z, --search-zip            Decompress and search .gz files"
    put "  -n, --line-number           Show line numbers"
    put "  -H, --with-filename         Print filename for each match"
    put "  --no-filename               Suppress filename prefix"
    put "  --heading                   Group matches under file header"
    put "  -c, --count                 Print matching line count per file"
    put "  -l, --files-with-matches    Print only filenames with matches"
    put "  -o, --only-matching         Print only matched substring(s)"
    put "  -q, --quiet                 Suppress output; exit 0 on first match"
    put "  -m, --max-count <N>         Stop after N matching lines per file"
    put "  -A <N> / -B <N> / -C <N>    After / Before / Context lines"
    put "  -t, --type <TYPE>           Search only files matching language type"
    put "  -T, --type-not <TYPE>       Exclude files matching language type"
    put "  --type-list                 Show supported -t language types"
    put "  -g, --glob <PATTERN>        Include or exclude (!pat) files by glob"
    put "  --max-filesize <SIZE>       Skip files larger than SIZE (e.g. 500K, 10M)"
    put "  -a, --text                  Search binary files as text"
    put "  --hidden                    Search hidden files and directories"
    put "  --no-ignore                 Do not skip .gitignore / .rgignore / .git / node_modules"
    put "  -u / -uu / -uuu             Unrestricted level (1=no-ignore, 2=+hidden, 3=+binary)"
    put "  --sort path                 Sort discovered files by path"
    put "  --files                     List searchable files without searching"
    put "  --json                      Emit JSON Lines match records"
    put "  --stats                     Print scan summary statistics"
    put "  --color <auto|always|never> Highlight matches (default: auto)"
    put "  -V, --version               Print version"
    put "  -h, --help                  Print help"

fn cg_print_types():
    put "cl:   *.cl, *.zk"
    put "c:    *.c, *.h"
    put "cpp:  *.cpp, *.cc, *.cxx, *.hpp, *.hh"
    put "rust: *.rs"
    put "py:   *.py, *.pyi"
    put "js:   *.js, *.mjs, *.cjs, *.jsx"
    put "ts:   *.ts, *.mts, *.tsx"
    put "go:   *.go"
    put "sh:   *.sh, *.bash, *.zsh"
    put "sql:  *.sql"
    put "md:   *.md, *.markdown"
    put "json: *.json, *.jsonl"
    put "yaml: *.yml, *.yaml"
    put "toml: *.toml"
    put "html: *.html, *.htm"
    put "css:  *.css, *.scss"
    put "txt:  *.txt"

fn cg_type_matches(t: string, name: string) -> int:
    if t == "cl":
        return if cg_glob_match("*.cl", name) == 1 or cg_glob_match("*.zk", name) == 1: 1 else: 0
    if t == "c":
        return if cg_glob_match("*.c", name) == 1 or cg_glob_match("*.h", name) == 1: 1 else: 0
    if t == "cpp":
        return if cg_glob_match("*.cpp", name) == 1 or cg_glob_match("*.cc", name) == 1 or cg_glob_match("*.cxx", name) == 1 or cg_glob_match("*.hpp", name) == 1: 1 else: 0
    if t == "rust" or t == "rs":
        return cg_glob_match("*.rs", name)
    if t == "py":
        return if cg_glob_match("*.py", name) == 1 or cg_glob_match("*.pyi", name) == 1: 1 else: 0
    if t == "js":
        return if cg_glob_match("*.js", name) == 1 or cg_glob_match("*.mjs", name) == 1 or cg_glob_match("*.jsx", name) == 1: 1 else: 0
    if t == "ts":
        return if cg_glob_match("*.ts", name) == 1 or cg_glob_match("*.tsx", name) == 1: 1 else: 0
    if t == "go":
        return cg_glob_match("*.go", name)
    if t == "sh":
        return if cg_glob_match("*.sh", name) == 1 or cg_glob_match("*.bash", name) == 1 or cg_glob_match("*.zsh", name) == 1: 1 else: 0
    if t == "sql":
        return cg_glob_match("*.sql", name)
    if t == "md":
        return if cg_glob_match("*.md", name) == 1 or cg_glob_match("*.markdown", name) == 1: 1 else: 0
    if t == "json":
        return if cg_glob_match("*.json", name) == 1 or cg_glob_match("*.jsonl", name) == 1: 1 else: 0
    if t == "yaml":
        return if cg_glob_match("*.yml", name) == 1 or cg_glob_match("*.yaml", name) == 1: 1 else: 0
    if t == "toml":
        return cg_glob_match("*.toml", name)
    if t == "html":
        return if cg_glob_match("*.html", name) == 1 or cg_glob_match("*.htm", name) == 1: 1 else: 0
    if t == "css":
        return if cg_glob_match("*.css", name) == 1 or cg_glob_match("*.scss", name) == 1: 1 else: 0
    if t == "txt":
        return cg_glob_match("*.txt", name)
    return 0

fn cg_parse_size(s: string) -> int:
    n := len(s)
    if n == 0:
        return 0
    last := cg_lower_byte(byte_at(s, n - 1))
    if last == 107:
        return int(substring(s, 0, n - 1)) * 1024
    if last == 109:
        return int(substring(s, 0, n - 1)) * 1048576
    if last == 103:
        return int(substring(s, 0, n - 1)) * 1073741824
    return int(s)

fn cg_esc() -> string:
    b := mem_alloc(2)
    ptr_write_u8(b, 27)
    s := str_from_parts(b, 1)
    mem_free(b)
    return s

fn cg_json_escape(s: string) -> string:
    n := len(s)
    buf := mem_alloc(n * 2 + 4)
    mut o := 0
    mut i := 0
    while i < n:
        c := byte_at(s, i)
        if c == 34:
            ptr_write_u8(ptr_add(buf, o), 92)
            ptr_write_u8(ptr_add(buf, o + 1), 34)
            o = o + 2
        elif c == 92:
            ptr_write_u8(ptr_add(buf, o), 92)
            ptr_write_u8(ptr_add(buf, o + 1), 92)
            o = o + 2
        elif c == 9:
            ptr_write_u8(ptr_add(buf, o), 92)
            ptr_write_u8(ptr_add(buf, o + 1), 116)
            o = o + 2
        elif c == 13:
            ptr_write_u8(ptr_add(buf, o), 92)
            ptr_write_u8(ptr_add(buf, o + 1), 114)
            o = o + 2
        elif c == 10:
            ptr_write_u8(ptr_add(buf, o), 92)
            ptr_write_u8(ptr_add(buf, o + 1), 110)
            o = o + 2
        elif c >= 32:
            ptr_write_u8(ptr_add(buf, o), c)
            o = o + 1
        i = i + 1
    out := str_from_parts(buf, o)
    mem_free(buf)
    return out

fn cg_basename(p: string) -> string:
    mut i := len(p) - 1
    while i >= 0:
        c := byte_at(p, i)
        if c == 47 or c == 92:
            return substring(p, i + 1, len(p) - i - 1)
        i = i - 1
    return p

fn cg_is_default_ignored(name: string) -> int:
    if name == ".git" or name == "node_modules" or name == "target" or name == "__pycache__" or name == ".svn" or name == ".hg":
        return 1
    return 0

fn cg_load_ignore_file(ig_path: string, &pats: vector[string]):
    if file_exists(ig_path) == 0:
        return
    raw := file_read(ig_path)
    mut ls := 0
    mut i := 0
    n := len(raw)
    while i <= n:
        if i == n or byte_at(raw, i) == 10:
            ln := str_trim(substring(raw, ls, i - ls))
            ls = i + 1
            if ln != "" and byte_at(ln, 0) != 35:
                mut p := ln
                if len(p) > 0 and byte_at(p, len(p) - 1) == 47:
                    p = substring(p, 0, len(p) - 1)
                if len(p) > 0 and byte_at(p, 0) == 47:
                    p = substring(p, 1, len(p) - 1)
                if p != "":
                    list_push(pats, p)
        i = i + 1

fn cg_load_ignores(dir_path: string, &pats: vector[string]):
    cg_load_ignore_file(dir_path + "/.gitignore", pats)
    cg_load_ignore_file(dir_path + "/.rgignore", pats)

// Last matching ignore rule wins (supports !negation rules)
fn cg_matches_ignore(name: string, rel: string, &pats: vector[string]) -> int:
    mut ignored := 0
    mut i := 0
    while i < list_size(pats):
        p := pats[(i)]
        if len(p) > 0 and byte_at(p, 0) == 33:
            neg_p := substring(p, 1, len(p) - 1)
            if cg_glob_match(neg_p, name) == 1 or cg_glob_match(neg_p, rel) == 1:
                ignored = 0
        else:
            if cg_glob_match(p, name) == 1 or cg_glob_match(p, rel) == 1:
                ignored = 1
        i = i + 1
    return ignored

fn cg_file_allowed(name: string, rel: string, &globs: vector[string], &inc_types: vector[string], &exc_types: vector[string]) -> int:
    mut ti := 0
    while ti < list_size(exc_types):
        if cg_type_matches(exc_types[(ti)], name) == 1:
            return 0
        ti = ti + 1
    if list_size(inc_types) > 0:
        mut tok := 0
        ti = 0
        while ti < list_size(inc_types):
            if cg_type_matches(inc_types[(ti)], name) == 1:
                tok = 1
                break
            ti = ti + 1
        if tok == 0:
            return 0

    mut has_inc := 0
    mut inc_ok := 0
    mut i := 0
    while i < list_size(globs):
        g := globs[(i)]
        if len(g) > 0 and byte_at(g, 0) == 33:
            ex := substring(g, 1, len(g) - 1)
            if cg_glob_match(ex, name) == 1 or cg_glob_match(ex, rel) == 1:
                return 0
        else:
            has_inc = 1
            if cg_glob_match(g, name) == 1 or cg_glob_match(g, rel) == 1:
                inc_ok = 1
        i = i + 1
    if has_inc == 1 and inc_ok == 0:
        return 0
    return 1

fn cg_collect_files(path: string, hidden: int, no_ignore: int, &globs: vector[string], &inc_types: vector[string], &exc_types: vector[string], &ig_pats: vector[string], &out_files: vector[string]):
    if fs_is_dir(path) == 1:
        local_ig := vector[string]()
        mut ki := 0
        while ki < list_size(ig_pats):
            list_push(local_ig, ig_pats[(ki)])
            ki = ki + 1
        if no_ignore == 0:
            cg_load_ignores(path, local_ig)
        entries := fs_list_dir(path)
        mut i := 0
        while i < len(entries):
            name := entries[i]
            if name != "." and name != "..":
                mut skip := 0
                if hidden == 0 and len(name) > 0 and byte_at(name, 0) == 46:
                    skip = 1
                if no_ignore == 0 and cg_is_default_ignored(name) == 1:
                    skip = 1
                mut full := path + "/" + name
                if len(path) > 0 and byte_at(path, len(path) - 1) == 47:
                    full = path + name
                if no_ignore == 0 and skip == 0 and cg_matches_ignore(name, full, local_ig) == 1:
                    skip = 1
                if skip == 0:
                    if fs_is_dir(full) == 1:
                        cg_collect_files(full, hidden, no_ignore, globs, inc_types, exc_types, local_ig, out_files)
                    else:
                        if cg_file_allowed(name, full, globs, inc_types, exc_types) == 1:
                            list_push(out_files, full)
            i = i + 1
    else:
        name := cg_basename(path)
        if cg_file_allowed(name, path, globs, inc_types, exc_types) == 1:
            list_push(out_files, path)

fn cg_sort_strings(&arr: vector[string]):
    n := list_size(arr)
    mut i := 1
    while i < n:
        key := arr[(i)]
        mut j := i - 1
        while j >= 0 and arr[(j)] > key:
            arr[(j + 1)] = arr[(j)]
            j = j - 1
        arr[(j + 1)] = key
        i = i + 1

fn cg_new_caps() -> vector[int]:
    c := vector[int]()
    mut i := 0
    while i < 10:
        list_push(c, -1)
        i = i + 1
    return c

fn cg_find_any_pat(buf: ptr, ls: int, le: int, &pats: vector[string], &is_rx: vector[int], &icases: vector[int], &skips: vector[vector[int]], multiline: int, word_only: int, off: int, &ms: int, &me: int, &cap_s: vector[int], &cap_e: vector[int]) -> int:
    mut best_s := le + 1
    mut best_e := le + 1
    np := list_size(pats)
    mut pi := 0
    while pi < np:
        mut ts := 0
        mut te := 0
        mut hit := 0
        tcs := cg_new_caps()
        tce := cg_new_caps()
        if is_rx[(pi)] == 1:
            hit = cg_find_regex_caps(buf, ls, le, pats[(pi)], icases[(pi)], multiline, word_only, off, ts, te, tcs, tce)
        else:
            hit = cg_find_literal_bmh(buf, ls, le, pats[(pi)], skips[(pi)], icases[(pi)], word_only, off, ts, te)
            if hit == 1:
                tcs[(0)] = ts
                tce[(0)] = te
        if hit == 1 and (ts < best_s or (ts == best_s and te > best_e)):
            best_s = ts
            best_e = te
            mut k := 0
            while k < 10:
                cap_s[(k)] = tcs[(k)]
                cap_e[(k)] = tce[(k)]
                k = k + 1
        pi = pi + 1
    if best_s <= le:
        ms = best_s
        me = best_e
        return 1
    return 0

fn cg_expand_repl(buf: ptr, repl: string, &cap_s: vector[int], &cap_e: vector[int]) -> string:
    mut out := ""
    mut i := 0
    n := len(repl)
    while i < n:
        if byte_at(repl, i) == 36 and i + 1 < n:
            d := byte_at(repl, i + 1)
            if d >= 48 and d <= 57:
                idx := d - 48
                cs := cap_s[(idx)]
                ce := cap_e[(idx)]
                if cs >= 0 and ce >= cs:
                    out = out + cg_ptr_slice_str(buf, cs, ce)
                i = i + 2
            else:
                out = out + substring(repl, i, 1)
                i = i + 1
        else:
            out = out + substring(repl, i, 1)
            i = i + 1
    return out

fn cg_format_line(buf: ptr, ls: int, le: int, &pats: vector[string], &is_rx: vector[int], &icases: vector[int], &skips: vector[vector[int]], multiline: int, word_only: int, use_color: int, has_repl: int, repl: string) -> string:
    if use_color == 0 and has_repl == 0:
        return cg_ptr_slice_str(buf, ls, le)
    esc := cg_esc()
    mut out := ""
    mut cur := ls
    cap_s := cg_new_caps()
    cap_e := cg_new_caps()
    while cur <= le:
        mut ms := 0
        mut me := 0
        if cg_find_any_pat(buf, ls, le, pats, is_rx, icases, skips, multiline, word_only, cur, ms, me, cap_s, cap_e) == 1 and me > ms:
            if ms > cur:
                out = out + cg_ptr_slice_str(buf, cur, ms)
            rep_txt := if has_repl == 1: cg_expand_repl(buf, repl, cap_s, cap_e) else: cg_ptr_slice_str(buf, ms, me)
            if use_color == 1:
                out = out + esc + "[1;31m" + rep_txt + esc + "[0m"
            else:
                out = out + rep_txt
            cur = me
        else:
            break
    if cur < le:
        out = out + cg_ptr_slice_str(buf, cur, le)
    return out

fn cg_decompress_gz_ptr(raw_buf: ptr, raw_len: int, &out_len: int) -> ptr:
    gz := vector[int]()
    mut i := 0
    while i < raw_len:
        list_push(gz, ptr_read_u8(ptr_add(raw_buf, i)) & 255)
        i = i + 1
    dec := gzip_decompress(gz)
    dn := list_size(dec)
    if dn == 0:
        out_len = 0
        return null
    dbuf := mem_alloc(dn + 4)
    mut j := 0
    while j < dn:
        ptr_write_u8(ptr_add(dbuf, j), dec[(j)] & 255)
        j = j + 1
    out_len = dn
    return dbuf

fn cg_line_col_at(buf: ptr, offset: int, &out_line: int, &out_col: int):
    mut line := 1
    mut ls := 0
    mut i := 0
    while i < offset:
        if (ptr_read_u8(ptr_add(buf, i)) & 255) == 10:
            line = line + 1
            ls = i + 1
        i = i + 1
    out_line = line
    out_col = (offset - ls) + 1

fn cg_search_file(path: string, &pats: vector[string], &is_rx: vector[int], &icases: vector[int], &skips: vector[vector[int]], multiline: int, search_zip: int, word_only: int, invert: int, show_fname: int, show_lnum: int, heading: int, count_only: int, files_only: int, only_matching: int, quiet: int, max_count: int, max_bytes: int, ctx_before: int, ctx_after: int, allow_bin: int, json_out: int, use_color: int, has_repl: int, repl: string, write_inplace: int, &total_bytes: int, &total_matches: int) -> int:
    mut n := 0
    mut ok := 0
    mut too_big := 0
    mut buf := cg_read_file_ptr(path, max_bytes, n, ok, too_big)
    if ok == 0 or buf == null:
        return 0
    if search_zip == 1 and n >= 2 and (ptr_read_u8(buf) & 255) == 31 and (ptr_read_u8(ptr_add(buf, 1)) & 255) == 139:
        mut dn := 0
        dbuf := cg_decompress_gz_ptr(buf, n, dn)
        mem_free(buf)
        if dbuf == null:
            return 0
        buf = dbuf
        n = dn
    total_bytes = total_bytes + n
    if allow_bin == 0 and cg_is_binary_ptr(buf, n) == 1:
        mem_free(buf)
        return 0

    // Multiline mode (-U)
    if multiline == 1:
        mut cur := 0
        mut file_matches := 0
        cap_s := cg_new_caps()
        cap_e := cg_new_caps()
        mut new_content := ""
        mut last_cp := 0
        while cur <= n:
            if max_count > 0 and file_matches >= max_count:
                break
            mut ms := 0
            mut me := 0
            if cg_find_any_pat(buf, 0, n, pats, is_rx, icases, skips, 1, word_only, cur, ms, me, cap_s, cap_e) == 1 and me > ms:
                file_matches = file_matches + 1
                total_matches = total_matches + 1
                if quiet == 1:
                    mem_free(buf)
                    return 1
                mut lno := 1
                mut cno := 1
                cg_line_col_at(buf, ms, lno, cno)
                mtxt := cg_ptr_slice_str(buf, ms, me)
                if write_inplace == 1 and has_repl == 1 and path != "-":
                    if ms > last_cp:
                        new_content = new_content + cg_ptr_slice_str(buf, last_cp, ms)
                    new_content = new_content + cg_expand_repl(buf, repl, cap_s, cap_e)
                    last_cp = me
                elif files_only == 0 and count_only == 0:
                    if json_out == 1:
                        put "{\"file\":\"" + cg_json_escape(path) + "\",\"line\":" + str(lno) + ",\"col\":" + str(cno) + ",\"text\":\"" + cg_json_escape(mtxt) + "\"}"
                    else:
                        mut pref := ""
                        if show_fname == 1:
                            pref = path + ":"
                        if show_lnum == 1:
                            pref = pref + str(lno) + ":"
                        out_txt := if has_repl == 1: cg_expand_repl(buf, repl, cap_s, cap_e) else: mtxt
                        put pref + out_txt
                cur = me
            else:
                break
        if write_inplace == 1 and has_repl == 1 and file_matches > 0 and path != "-":
            if last_cp < n:
                new_content = new_content + cg_ptr_slice_str(buf, last_cp, n)
            cg_write_str_file(path, new_content)
        if file_matches > 0:
            if files_only == 1:
                put path
            elif count_only == 1:
                if show_fname == 1:
                    put path + ":" + str(file_matches)
                else:
                    put str(file_matches)
        mem_free(buf)
        return file_matches

    lstarts := vector[int]()
    lends := vector[int]()
    mut ls := 0
    mut i := 0
    while i <= n:
        if i == n or (ptr_read_u8(ptr_add(buf, i)) & 255) == 10:
            if i == n and ls == n:
                break
            mut le := i
            if le > ls and (ptr_read_u8(ptr_add(buf, le - 1)) & 255) == 13:
                le = le - 1
            list_push(lstarts, ls)
            list_push(lends, le)
            ls = i + 1
        i = i + 1

    nlines := list_size(lstarts)
    is_match := vector[int]()
    first_col := vector[int]()
    cap_s := cg_new_caps()
    cap_e := cg_new_caps()
    mut li := 0
    mut file_matches := 0
    while li < nlines:
        s := lstarts[(li)]
        e := lends[(li)]
        mut ms := 0
        mut me := 0
        mut hit := 0
        if max_count <= 0 or file_matches < max_count:
            hit = cg_find_any_pat(buf, s, e, pats, is_rx, icases, skips, 0, word_only, s, ms, me, cap_s, cap_e)
            if invert == 1:
                hit = if hit == 1: 0 else: 1
                ms = s
        list_push(is_match, hit)
        list_push(first_col, (ms - s) + 1)
        if hit == 1:
            file_matches = file_matches + 1
            if quiet == 1:
                total_matches = total_matches + 1
                mem_free(buf)
                return 1
        li = li + 1

    if file_matches == 0:
        mem_free(buf)
        return 0

    total_matches = total_matches + file_matches
    if write_inplace == 1 and has_repl == 1 and path != "-":
        mut new_content := ""
        li = 0
        while li < nlines:
            s := lstarts[(li)]
            e := lends[(li)]
            if is_match[(li)] == 1 and invert == 0:
                new_content = new_content + cg_format_line(buf, s, e, pats, is_rx, icases, skips, 0, word_only, 0, 1, repl) + "\n"
            else:
                new_content = new_content + cg_ptr_slice_str(buf, s, e) + "\n"
            li = li + 1
        cg_write_str_file(path, new_content)

    if files_only == 1:
        put path
        mem_free(buf)
        return file_matches
    if count_only == 1:
        if show_fname == 1:
            put path + ":" + str(file_matches)
        else:
            put str(file_matches)
        mem_free(buf)
        return file_matches

    to_print := vector[int]()
    li = 0
    while li < nlines:
        list_push(to_print, 0)
        li = li + 1
    li = 0
    while li < nlines:
        if is_match[(li)] == 1:
            mut b := li - ctx_before
            if b < 0:
                b = 0
            mut a := li + ctx_after
            if a >= nlines:
                a = nlines - 1
            mut k := b
            while k <= a:
                to_print[(k)] = 1
                k = k + 1
        li = li + 1

    if heading == 1 and show_fname == 1 and json_out == 0:
        put path

    li = 0
    mut last_printed := -2
    while li < nlines:
        if to_print[(li)] == 1:
            if (ctx_before > 0 or ctx_after > 0) and last_printed >= 0 and li > last_printed + 1 and json_out == 0:
                put "--"
            last_printed = li
            s := lstarts[(li)]
            e := lends[(li)]
            if json_out == 1 and is_match[(li)] == 1:
                line_txt := cg_json_escape(cg_ptr_slice_str(buf, s, e))
                put "{\"file\":\"" + cg_json_escape(path) + "\",\"line\":" + str(li + 1) + ",\"col\":" + str(first_col[(li)]) + ",\"text\":\"" + line_txt + "\"}"
            elif only_matching == 1 and invert == 0 and is_match[(li)] == 1:
                mut cur := s
                while cur <= e:
                    mut ms := 0
                    mut me := 0
                    if cg_find_any_pat(buf, s, e, pats, is_rx, icases, skips, 0, word_only, cur, ms, me, cap_s, cap_e) == 1 and me > ms:
                        mut pref := ""
                        if show_fname == 1 and heading == 0:
                            pref = path + ":"
                        if show_lnum == 1:
                            pref = pref + str(li + 1) + ":"
                        put pref + cg_ptr_slice_str(buf, ms, me)
                        cur = me
                    else:
                        break
            else:
                sep := if is_match[(li)] == 1: ":" else: "-"
                mut pref := ""
                if show_fname == 1 and heading == 0:
                    pref = path + sep
                if show_lnum == 1:
                    pref = pref + str(li + 1) + sep
                txt := if is_match[(li)] == 1 and invert == 0: cg_format_line(buf, s, e, pats, is_rx, icases, skips, 0, word_only, use_color, has_repl, repl) else: cg_ptr_slice_str(buf, s, e)
                put pref + txt
        li = li + 1

    mem_free(buf)
    return file_matches

fn main() -> int:
    if sys_argc() == 0 or sys_arg_has("-h") == 1 or sys_arg_has("--help") == 1:
        print_usage()
        return 0
    if sys_arg_has("-V") == 1 or sys_arg_has("--version") == 1:
        put "cluster-grep 1.2.0 (pure Cluster)"
        return 0
    if sys_arg_has("--type-list") == 1:
        cg_print_types()
        return 0

    mut case_mode := 0
    mut fixed_str := 0
    mut word_only := 0
    mut invert := 0
    mut multiline := 0
    mut search_zip := 0
    mut show_lnum := -1
    mut fname_mode := -1
    mut heading := 0
    mut count_only := 0
    mut files_only := 0
    mut only_matching := 0
    mut quiet := 0
    mut max_count := 0
    mut max_bytes := 0
    mut ctx_before := 0
    mut ctx_after := 0
    mut allow_bin := 0
    mut hidden := 0
    mut no_ignore := 0
    mut list_files := 0
    mut json_out := 0
    mut show_stats := 0
    mut sort_path := 0
    mut has_repl := 0
    mut repl := ""
    mut write_inplace := 0
    mut color_mode := "auto"

    raw_pats := vector[string]()
    globs := vector[string]()
    inc_types := vector[string]()
    exc_types := vector[string]()
    pos := vector[string]()

    argc := sys_argc()
    mut i := 0
    while i < argc:
        a := sys_arg(i)
        if a == "-i" or a == "--ignore-case":
            case_mode = 1
        elif a == "-s" or a == "--case-sensitive":
            case_mode = 0
        elif a == "-S" or a == "--smart-case":
            case_mode = 2
        elif a == "-F" or a == "--fixed-strings":
            fixed_str = 1
        elif a == "-w" or a == "--word-regexp":
            word_only = 1
        elif a == "-v" or a == "--invert-match":
            invert = 1
        elif a == "-U" or a == "--multiline":
            multiline = 1
        elif a == "-z" or a == "--search-zip":
            search_zip = 1
        elif a == "-n" or a == "--line-number":
            show_lnum = 1
        elif a == "-H" or a == "--with-filename":
            fname_mode = 1
        elif a == "--no-filename":
            fname_mode = 0
        elif a == "--heading":
            heading = 1
        elif a == "--no-heading":
            heading = 0
        elif a == "-c" or a == "--count":
            count_only = 1
        elif a == "-l" or a == "--files-with-matches":
            files_only = 1
        elif a == "-o" or a == "--only-matching":
            only_matching = 1
        elif a == "-q" or a == "--quiet":
            quiet = 1
        elif a == "-a" or a == "--text":
            allow_bin = 1
        elif a == "--hidden":
            hidden = 1
        elif a == "--no-ignore":
            no_ignore = 1
        elif a == "-u":
            no_ignore = 1
        elif a == "-uu":
            no_ignore = 1
            hidden = 1
        elif a == "-uuu":
            no_ignore = 1
            hidden = 1
            allow_bin = 1
        elif a == "--sort":
            if i + 1 >= argc:
                put "Error: missing value for --sort"
                return 2
            i = i + 1
            if sys_arg(i) == "path":
                sort_path = 1
        elif a == "--files":
            list_files = 1
        elif a == "--json":
            json_out = 1
        elif a == "--stats":
            show_stats = 1
        elif a == "--write":
            write_inplace = 1
        elif a == "-e" or a == "--regexp":
            if i + 1 >= argc:
                put "Error: missing pattern for " + a
                return 2
            i = i + 1
            list_push(raw_pats, sys_arg(i))
        elif a == "-f" or a == "--file":
            if i + 1 >= argc:
                put "Error: missing pattern file for " + a
                return 2
            i = i + 1
            pf := sys_arg(i)
            if file_exists(pf) == 0:
                put "Error: pattern file not found: " + pf
                return 2
            praw := file_read(pf)
            mut pls := 0
            mut pi2 := 0
            while pi2 <= len(praw):
                if pi2 == len(praw) or byte_at(praw, pi2) == 10:
                    pln := str_trim(substring(praw, pls, pi2 - pls))
                    pls = pi2 + 1
                    if pln != "":
                        list_push(raw_pats, pln)
                pi2 = pi2 + 1
        elif a == "-r" or a == "--replace":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            has_repl = 1
            repl = sys_arg(i)
        elif a == "-m" or a == "--max-count":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            max_count = int(sys_arg(i))
        elif a == "--max-filesize":
            if i + 1 >= argc:
                put "Error: missing value for --max-filesize"
                return 2
            i = i + 1
            max_bytes = cg_parse_size(sys_arg(i))
        elif a == "-t" or a == "--type":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            list_push(inc_types, sys_arg(i))
        elif a == "-T" or a == "--type-not":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            list_push(exc_types, sys_arg(i))
        elif a == "-A":
            if i + 1 >= argc:
                put "Error: missing value for -A"
                return 2
            i = i + 1
            ctx_after = int(sys_arg(i))
        elif a == "-B":
            if i + 1 >= argc:
                put "Error: missing value for -B"
                return 2
            i = i + 1
            ctx_before = int(sys_arg(i))
        elif a == "-C":
            if i + 1 >= argc:
                put "Error: missing value for -C"
                return 2
            i = i + 1
            cval := int(sys_arg(i))
            ctx_before = cval
            ctx_after = cval
        elif a == "-g" or a == "--glob":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            list_push(globs, sys_arg(i))
        elif a == "--color":
            if i + 1 >= argc:
                put "Error: missing value for --color"
                return 2
            i = i + 1
            color_mode = sys_arg(i)
        else:
            list_push(pos, a)
        i = i + 1

    if list_files == 1:
        targets := vector[string]()
        if list_size(pos) == 0:
            list_push(targets, ".")
        else:
            mut pi := 0
            while pi < list_size(pos):
                list_push(targets, pos[(pi)])
                pi = pi + 1
        files := vector[string]()
        ig := vector[string]()
        mut ti := 0
        while ti < list_size(targets):
            cg_collect_files(targets[(ti)], hidden, no_ignore, globs, inc_types, exc_types, ig, files)
            ti = ti + 1
        if sort_path == 1:
            cg_sort_strings(files)
        mut fi := 0
        while fi < list_size(files):
            put files[(fi)]
            fi = fi + 1
        return 0

    mut path_start := 0
    if list_size(raw_pats) == 0:
        if list_size(pos) == 0:
            print_usage()
            return 2
        list_push(raw_pats, pos[(0)])
        path_start = 1

    is_rx := vector[int]()
    icases := vector[int]()
    skips := vector[vector[int]]()
    mut pi := 0
    while pi < list_size(raw_pats):
        p := raw_pats[(pi)]
        rx := if fixed_str == 1: 0 else: cg_has_regex_meta(p)
        ic := if case_mode == 1: 1 else: (if case_mode == 2 and cg_has_upper(p) == 0: 1 else: 0)
        list_push(is_rx, rx)
        list_push(icases, ic)
        list_push(skips, cg_build_bmh_skip(p, ic))
        pi = pi + 1

    mut use_color := 0
    if color_mode == "always":
        use_color = 1
    elif color_mode == "never" or json_out == 1:
        use_color = 0
    else:
        if isatty(1) == 1:
            use_color = 1

    files := vector[string]()
    mut from_stdin := 0
    if path_start >= list_size(pos):
        if isatty(0) == 0:
            from_stdin = 1
            list_push(files, "-")
        else:
            ig := vector[string]()
            cg_collect_files(".", hidden, no_ignore, globs, inc_types, exc_types, ig, files)
    else:
        ig := vector[string]()
        mut k := path_start
        while k < list_size(pos):
            p := pos[(k)]
            if p == "-":
                from_stdin = 1
                list_push(files, "-")
            else:
                cg_collect_files(p, hidden, no_ignore, globs, inc_types, exc_types, ig, files)
            k = k + 1

    if sort_path == 1:
        cg_sort_strings(files)

    mut show_fname := 1
    if fname_mode >= 0:
        show_fname = fname_mode
    elif list_size(files) <= 1 and (from_stdin == 1 or (path_start < list_size(pos) and fs_is_dir(pos[(path_start)]) == 0)):
        show_fname = 0
    if show_lnum < 0:
        show_lnum = if from_stdin == 1 and list_size(files) == 1: 0 else: 1

    t0 := clock()
    mut total_bytes := 0
    mut total_matches := 0
    mut files_matched := 0
    mut fi := 0
    while fi < list_size(files):
        m := cg_search_file(files[(fi)], raw_pats, is_rx, icases, skips, multiline, search_zip, word_only, invert, show_fname, show_lnum, heading, count_only, files_only, only_matching, quiet, max_count, max_bytes, ctx_before, ctx_after, allow_bin, json_out, use_color, has_repl, repl, write_inplace, total_bytes, total_matches)
        if m > 0:
            files_matched = files_matched + 1
            if quiet == 1:
                return 0
        fi = fi + 1

    if show_stats == 1 and quiet == 0:
        t1 := clock()
        ms := (t1 - t0) / 1000
        put "---"
        put str(total_matches) + " matches in " + str(files_matched) + " files (" + str(list_size(files)) + " scanned, " + str(total_bytes) + " bytes, " + str(ms) + " ms)"

    if total_matches > 0:
        return 0
    return 1
