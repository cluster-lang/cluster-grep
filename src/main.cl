// CLI Entry Point for cluster-grep (Zero-Dependency Pure-Cluster Ripgrep Alternative).

import std.sysutil
import std.strings
import src.grep_engine

fn print_usage():
    put "cluster-grep 1.0.0 - Zero-Dependency Pure-Cluster Fast Code Search (rg-compatible)"
    put ""
    put "USAGE:"
    put "  cluster-grep [OPTIONS] <PATTERN> [PATH...]"
    put "  cluster-grep --files [PATH...] [-g <glob>] [--hidden] [--no-ignore]"
    put ""
    put "OPTIONS:"
    put "  -i, --ignore-case         Case-insensitive search"
    put "  -F, --fixed-strings       Treat PATTERN as literal string (fast ptr scan)"
    put "  -w, --word-regexp         Match whole words only"
    put "  -v, --invert-match        Select non-matching lines"
    put "  -n, --line-number         Show line numbers (default when searching files)"
    put "  -c, --count               Print matching line count per file"
    put "  -l, --files-with-matches  Print only filenames with matches"
    put "  -o, --only-matching       Print only matched substring(s)"
    put "  -A <N>                    Print N lines after each match"
    put "  -B <N>                    Print N lines before each match"
    put "  -C <N>                    Print N lines before and after each match"
    put "  -g, --glob <PATTERN>      Include or exclude (!pat) files by glob"
    put "  -a, --text                Search binary files as text"
    put "  --hidden                  Search hidden files and directories"
    put "  --no-ignore               Do not skip .gitignore / .git / node_modules"
    put "  --files                   List searchable files without searching"
    put "  --json                    Emit JSON Lines match records"
    put "  --stats                   Print scan summary statistics"
    put "  --color <auto|always|never>  Highlight matches (default: auto)"
    put "  -V, --version             Print version"
    put "  -h, --help                Print help"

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

fn cg_load_gitignore(dir_path: string, &pats: vector[string]):
    gi := dir_path + "/.gitignore"
    if file_exists(gi) == 0:
        return
    raw := file_read(gi)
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

fn cg_matches_ignore(name: string, rel: string, &pats: vector[string]) -> int:
    mut i := 0
    while i < list_size(pats):
        p := pats[(i)]
        if byte_at(p, 0) != 33:
            if cg_glob_match(p, name) == 1 or cg_glob_match(p, rel) == 1:
                return 1
        i = i + 1
    return 0

fn cg_glob_allowed(name: string, rel: string, &globs: vector[string]) -> int:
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

fn cg_collect_files(path: string, hidden: int, no_ignore: int, &globs: vector[string], &ig_pats: vector[string], &out_files: vector[string]):
    if fs_is_dir(path) == 1:
        local_ig := vector[string]()
        mut ki := 0
        while ki < list_size(ig_pats):
            list_push(local_ig, ig_pats[(ki)])
            ki = ki + 1
        if no_ignore == 0:
            cg_load_gitignore(path, local_ig)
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
                        cg_collect_files(full, hidden, no_ignore, globs, local_ig, out_files)
                    else:
                        if cg_glob_allowed(name, full, globs) == 1:
                            list_push(out_files, full)
            i = i + 1
    else:
        name := cg_basename(path)
        if cg_glob_allowed(name, path, globs) == 1:
            list_push(out_files, path)

fn cg_find_match(buf: ptr, ls: int, le: int, pat: string, use_regex: int, icase: int, word_only: int, off: int, &ms: int, &me: int) -> int:
    if use_regex == 1:
        return cg_find_regex_ptr(buf, ls, le, pat, icase, word_only, off, ms, me)
    return cg_find_literal_ptr(buf, ls, le, pat, icase, word_only, off, ms, me)

fn cg_esc() -> string:
    b := mem_alloc(2)
    ptr_write_u8(b, 27)
    s := str_from_parts(b, 1)
    mem_free(b)
    return s

fn cg_format_colored_line(buf: ptr, ls: int, le: int, pat: string, use_regex: int, icase: int, word_only: int, use_color: int) -> string:
    if use_color == 0:
        return cg_ptr_slice_str(buf, ls, le)
    esc := cg_esc()
    mut out := ""
    mut cur := ls
    while cur <= le:
        mut ms := 0
        mut me := 0
        if cg_find_match(buf, ls, le, pat, use_regex, icase, word_only, cur, ms, me) == 1 and me > ms:
            if ms > cur:
                out = out + cg_ptr_slice_str(buf, cur, ms)
            out = out + esc + "[1;31m" + cg_ptr_slice_str(buf, ms, me) + esc + "[0m"
            cur = me
        else:
            break
    if cur < le:
        out = out + cg_ptr_slice_str(buf, cur, le)
    return out

fn cg_search_file(path: string, pat: string, use_regex: int, icase: int, word_only: int, invert: int, show_fname: int, show_lnum: int, count_only: int, files_only: int, only_matching: int, ctx_before: int, ctx_after: int, allow_bin: int, json_out: int, use_color: int, &total_bytes: int, &total_matches: int) -> int:
    mut n := 0
    mut ok := 0
    buf := cg_read_file_ptr(path, n, ok)
    if ok == 0 or buf == null:
        return 0
    total_bytes = total_bytes + n
    if allow_bin == 0 and cg_is_binary_ptr(buf, n) == 1:
        mem_free(buf)
        return 0

    // Collect line offsets [ls, le)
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
    mut li := 0
    mut file_matches := 0
    while li < nlines:
        s := lstarts[(li)]
        e := lends[(li)]
        mut ms := 0
        mut me := 0
        mut hit := cg_find_match(buf, s, e, pat, use_regex, icase, word_only, s, ms, me)
        if invert == 1:
            hit = if hit == 1: 0 else: 1
            ms = s
        list_push(is_match, hit)
        list_push(first_col, (ms - s) + 1)
        if hit == 1:
            file_matches = file_matches + 1
        li = li + 1

    if file_matches == 0:
        mem_free(buf)
        return 0

    total_matches = total_matches + file_matches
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

    // Mark lines to print (matches + context)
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
                    if cg_find_match(buf, s, e, pat, use_regex, icase, word_only, cur, ms, me) == 1 and me > ms:
                        mut pref := ""
                        if show_fname == 1:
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
                if show_fname == 1:
                    pref = path + sep
                if show_lnum == 1:
                    pref = pref + str(li + 1) + sep
                txt := if is_match[(li)] == 1 and invert == 0: cg_format_colored_line(buf, s, e, pat, use_regex, icase, word_only, use_color) else: cg_ptr_slice_str(buf, s, e)
                put pref + txt
        li = li + 1

    mem_free(buf)
    return file_matches

fn main() -> int:
    if sys_argc() == 0 or sys_arg_has("-h") == 1 or sys_arg_has("--help") == 1:
        print_usage()
        return 0
    if sys_arg_has("-V") == 1 or sys_arg_has("--version") == 1:
        put "cluster-grep 1.0.0 (pure Cluster)"
        return 0

    mut icase := 0
    mut fixed_str := 0
    mut word_only := 0
    mut invert := 0
    mut show_lnum := -1
    mut count_only := 0
    mut files_only := 0
    mut only_matching := 0
    mut ctx_before := 0
    mut ctx_after := 0
    mut allow_bin := 0
    mut hidden := 0
    mut no_ignore := 0
    mut list_files := 0
    mut json_out := 0
    mut show_stats := 0
    mut color_mode := "auto"
    globs := vector[string]()
    pos := vector[string]()

    argc := sys_argc()
    mut i := 0
    while i < argc:
        a := sys_arg(i)
        if a == "-i" or a == "--ignore-case":
            icase = 1
        elif a == "-F" or a == "--fixed-strings":
            fixed_str = 1
        elif a == "-w" or a == "--word-regexp":
            word_only = 1
        elif a == "-v" or a == "--invert-match":
            invert = 1
        elif a == "-n" or a == "--line-number":
            show_lnum = 1
        elif a == "-c" or a == "--count":
            count_only = 1
        elif a == "-l" or a == "--files-with-matches":
            files_only = 1
        elif a == "-o" or a == "--only-matching":
            only_matching = 1
        elif a == "-a" or a == "--text":
            allow_bin = 1
        elif a == "--hidden":
            hidden = 1
        elif a == "--no-ignore":
            no_ignore = 1
        elif a == "--files":
            list_files = 1
        elif a == "--json":
            json_out = 1
        elif a == "--stats":
            show_stats = 1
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
            cg_collect_files(targets[(ti)], hidden, no_ignore, globs, ig, files)
            ti = ti + 1
        mut fi := 0
        while fi < list_size(files):
            put files[(fi)]
            fi = fi + 1
        return 0

    if list_size(pos) == 0:
        print_usage()
        return 2

    pat := pos[(0)]
    use_regex := if fixed_str == 1: 0 else: cg_has_regex_meta(pat)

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
    if list_size(pos) == 1:
        if isatty(0) == 0:
            from_stdin = 1
            list_push(files, "-")
        else:
            ig := vector[string]()
            cg_collect_files(".", hidden, no_ignore, globs, ig, files)
    else:
        ig := vector[string]()
        mut pi := 1
        while pi < list_size(pos):
            p := pos[(pi)]
            if p == "-":
                from_stdin = 1
                list_push(files, "-")
            else:
                cg_collect_files(p, hidden, no_ignore, globs, ig, files)
            pi = pi + 1

    mut show_fname := 1
    if list_size(files) <= 1 and (from_stdin == 1 or (list_size(pos) >= 2 and fs_is_dir(pos[(1)]) == 0)):
        show_fname = 0
    if show_lnum < 0:
        show_lnum = if from_stdin == 1 and list_size(files) == 1: 0 else: 1

    t0 := clock()
    mut total_bytes := 0
    mut total_matches := 0
    mut files_matched := 0
    mut fi := 0
    while fi < list_size(files):
        m := cg_search_file(files[(fi)], pat, use_regex, icase, word_only, invert, show_fname, show_lnum, count_only, files_only, only_matching, ctx_before, ctx_after, allow_bin, json_out, use_color, total_bytes, total_matches)
        if m > 0:
            files_matched = files_matched + 1
        fi = fi + 1

    if show_stats == 1:
        t1 := clock()
        ms := (t1 - t0) / 1000
        put "---"
        put str(total_matches) + " matches in " + str(files_matched) + " files (" + str(list_size(files)) + " scanned, " + str(total_bytes) + " bytes, " + str(ms) + " ms)"

    if total_matches > 0:
        return 0
    return 1
