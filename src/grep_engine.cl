// Pure-Cluster Fast Search Engine for cluster-grep (ptr-based literal BMH + Regex NFA).

import std.strings
import std.strbuf

extern fn fopen(path: ptr, mode: ptr) -> ptr
extern fn fdopen(fd: i32, mode: ptr) -> ptr
extern fn fread(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fclose(fp: ptr) -> int
extern fn isatty(fd: i32) -> i32
extern fn clock() -> int

fn cg_lower_byte(b: int) -> int:
    if b >= 65 and b <= 90:
        return b + 32
    return b

fn cg_is_word_char(b: int) -> int:
    if b >= 48 and b <= 57:
        return 1
    if b >= 65 and b <= 90:
        return 1
    if b >= 97 and b <= 122:
        return 1
    if b == 95:
        return 1
    return 0

fn cg_is_space(b: int) -> int:
    if b == 32 or b == 9 or b == 10 or b == 13 or b == 11 or b == 12:
        return 1
    return 0

fn cg_has_regex_meta(pat: string) -> int:
    mut i := 0
    n := len(pat)
    while i < n:
        c := byte_at(pat, i)
        if c == 46 or c == 42 or c == 43 or c == 63 or c == 94 or c == 36 or c == 91 or c == 93 or c == 40 or c == 41 or c == 124 or c == 92:
            return 1
        i = i + 1
    return 0

fn cg_read_file_ptr(path: string, &out_len: int, &ok: int) -> ptr:
    mut fp := null
    if path == "-":
        fp = fdopen(0, str_cstr("rb"))
    else:
        fp = fopen(str_cstr(path), str_cstr("rb"))
    if fp == null:
        ok = 0
        out_len = 0
        return null
    mut cap := 65536
    mut buf := mem_alloc(cap)
    mut total := 0
    while 1 == 1:
        if total + 32768 > cap:
            ncap := cap * 2
            nbuf := mem_realloc(buf, ncap)
            if nbuf == null:
                break
            buf = nbuf
            cap = ncap
        got := fread(ptr_add(buf, total), 1, 32768, fp)
        if got <= 0:
            break
        total = total + got
    if path != "-":
        fclose(fp)
    out_len = total
    ok = 1
    return buf

fn cg_is_binary_ptr(buf: ptr, n: int) -> int:
    limit := if n < 8192: n else: 8192
    mut i := 0
    while i < limit:
        if (ptr_read_u8(ptr_add(buf, i)) & 255) == 0:
            return 1
        i = i + 1
    return 0

// --- Glob matcher (* and ?) ---
fn cg_glob_match(pat: string, text: string) -> int:
    plen := len(pat)
    tlen := len(text)
    mut pi := 0
    mut ti := 0
    mut star := -1
    mut match_ti := 0
    while ti < tlen:
        if pi < plen and (byte_at(pat, pi) == 63 or byte_at(pat, pi) == byte_at(text, ti)):
            pi = pi + 1
            ti = ti + 1
        elif pi < plen and byte_at(pat, pi) == 42:
            star = pi
            match_ti = ti
            pi = pi + 1
        elif star != -1:
            pi = star + 1
            match_ti = match_ti + 1
            ti = match_ti
        else:
            return 0
    while pi < plen and byte_at(pat, pi) == 42:
        pi = pi + 1
    if pi == plen:
        return 1
    return 0

// --- Literal search on ptr line [ls, le) ---
fn cg_find_literal_ptr(buf: ptr, ls: int, le: int, pat: string, icase: int, word_only: int, start_off: int, &m_start: int, &m_end: int) -> int:
    plen := len(pat)
    if plen == 0:
        if start_off <= le:
            m_start = start_off
            m_end = start_off
            return 1
        return 0
    if le - start_off < plen:
        return 0
    p0 := if icase == 1: cg_lower_byte(byte_at(pat, 0)) else: byte_at(pat, 0)
    pstr := str_cstr(pat)
    mut i := start_off
    limit := le - plen
    while i <= limit:
        b := ptr_read_u8(ptr_add(buf, i)) & 255
        cb := if icase == 1: cg_lower_byte(b) else: b
        if cb == p0:
            mut j := 1
            mut ok := 1
            while j < plen:
                tb := ptr_read_u8(ptr_add(buf, i + j)) & 255
                pb := ptr_read_u8(ptr_add(pstr, j)) & 255
                if icase == 1:
                    if cg_lower_byte(tb) != cg_lower_byte(pb):
                        ok = 0
                        break
                else:
                    if tb != pb:
                        ok = 0
                        break
                j = j + 1
            if ok == 1:
                mut wok := 1
                if word_only == 1:
                    if i > ls and cg_is_word_char(ptr_read_u8(ptr_add(buf, i - 1)) & 255) == 1:
                        wok = 0
                    if i + plen < le and cg_is_word_char(ptr_read_u8(ptr_add(buf, i + plen)) & 255) == 1:
                        wok = 0
                if wok == 1:
                    m_start = i
                    m_end = i + plen
                    return 1
        i = i + 1
    return 0

// --- Regex Engine (supports ^ $ . * + ? [...] [^...] \d \w \s \b (a|b)) ---
fn _rx_class_match(pat: string, ci: int, ch: int, icase: int, &next_ci: int) -> int:
    n := len(pat)
    mut i := ci + 1
    mut neg := 0
    if i < n and byte_at(pat, i) == 94:
        neg = 1
        i = i + 1
    mut matched := 0
    mut first := 1
    tch := if icase == 1: cg_lower_byte(ch) else: ch
    while i < n:
        c := byte_at(pat, i)
        if c == 93 and first == 0:
            next_ci = i + 1
            if neg == 1:
                return if matched == 0: 1 else: 0
            return matched
        first = 0
        if c == 92 and i + 1 < n:
            ec := byte_at(pat, i + 1)
            if ec == 100 and ch >= 48 and ch <= 57:
                matched = 1
            elif ec == 119 and cg_is_word_char(ch) == 1:
                matched = 1
            elif ec == 115 and cg_is_space(ch) == 1:
                matched = 1
            else:
                eec := if icase == 1: cg_lower_byte(ec) else: ec
                if tch == eec:
                    matched = 1
            i = i + 2
        elif i + 2 < n and byte_at(pat, i + 1) == 45 and byte_at(pat, i + 2) != 93:
            lo := if icase == 1: cg_lower_byte(c) else: c
            hi := if icase == 1: cg_lower_byte(byte_at(pat, i + 2)) else: byte_at(pat, i + 2)
            if tch >= lo and tch <= hi:
                matched = 1
            i = i + 3
        else:
            cc := if icase == 1: cg_lower_byte(c) else: c
            if tch == cc:
                matched = 1
            i = i + 1
    next_ci = n
    return 0

fn _rx_atom_match(pat: string, pi: int, ch: int, icase: int, &next_pi: int) -> int:
    c := byte_at(pat, pi)
    if c == 46:
        next_pi = pi + 1
        return 1
    if c == 91:
        return _rx_class_match(pat, pi, ch, icase, next_pi)
    if c == 92 and pi + 1 < len(pat):
        ec := byte_at(pat, pi + 1)
        next_pi = pi + 2
        if ec == 100:
            return if ch >= 48 and ch <= 57: 1 else: 0
        if ec == 68:
            return if ch >= 48 and ch <= 57: 0 else: 1
        if ec == 119:
            return cg_is_word_char(ch)
        if ec == 87:
            return if cg_is_word_char(ch) == 1: 0 else: 1
        if ec == 115:
            return cg_is_space(ch)
        if ec == 83:
            return if cg_is_space(ch) == 1: 0 else: 1
        if icase == 1:
            return if cg_lower_byte(ch) == cg_lower_byte(ec): 1 else: 0
        return if ch == ec: 1 else: 0
    next_pi = pi + 1
    if icase == 1:
        return if cg_lower_byte(ch) == cg_lower_byte(c): 1 else: 0
    return if ch == c: 1 else: 0

fn _rx_atom_end(pat: string, pi: int) -> int:
    n := len(pat)
    if pi >= n:
        return n
    c := byte_at(pat, pi)
    if c == 92 and pi + 1 < n:
        return pi + 2
    if c == 91:
        mut i := pi + 1
        if i < n and byte_at(pat, i) == 94:
            i = i + 1
        if i < n and byte_at(pat, i) == 93:
            i = i + 1
        while i < n and byte_at(pat, i) != 93:
            if byte_at(pat, i) == 92 and i + 1 < n:
                i = i + 2
            else:
                i = i + 1
        return if i < n: i + 1 else: n
    if c == 40:
        mut depth := 1
        mut i := pi + 1
        while i < n and depth > 0:
            if byte_at(pat, i) == 92 and i + 1 < n:
                i = i + 2
            else:
                if byte_at(pat, i) == 40:
                    depth = depth + 1
                elif byte_at(pat, i) == 41:
                    depth = depth - 1
                i = i + 1
        return i
    return pi + 1

fn _rx_split_alts(pat: string) -> vector[string]:
    alts := vector[string]()
    mut depth := 0
    mut start := 0
    mut i := 0
    n := len(pat)
    while i < n:
        c := byte_at(pat, i)
        if c == 92 and i + 1 < n:
            i = i + 2
        else:
            if c == 40:
                depth = depth + 1
            elif c == 41 and depth > 0:
                depth = depth - 1
            elif c == 124 and depth == 0:
                list_push(alts, substring(pat, start, i - start))
                start = i + 1
            i = i + 1
    list_push(alts, substring(pat, start, n - start))
    return alts

fn _rx_match_here(buf: ptr, ls: int, le: int, pos: int, pat: string, pi: int, icase: int, &end_pos: int) -> int:
    plen := len(pat)
    if pi >= plen:
        end_pos = pos
        return 1
    c := byte_at(pat, pi)
    if c == 36 and pi + 1 == plen:
        if pos == le:
            end_pos = pos
            return 1
        return 0
    if c == 92 and pi + 1 < plen and byte_at(pat, pi + 1) == 98:
        prev_w := if pos > ls: cg_is_word_char(ptr_read_u8(ptr_add(buf, pos - 1)) & 255) else: 0
        curr_w := if pos < le: cg_is_word_char(ptr_read_u8(ptr_add(buf, pos)) & 255) else: 0
        if prev_w != curr_w:
            return _rx_match_here(buf, ls, le, pos, pat, pi + 2, icase, end_pos)
        return 0

    // Handle parenthesized group (a|b) with optional quantifier
    if c == 40:
        gend := _rx_atom_end(pat, pi)
        inner := if gend - pi >= 2: substring(pat, pi + 1, gend - pi - 2) else: ""
        quant := if gend < plen: byte_at(pat, gend) else: 0
        rest_pi := if quant == 42 or quant == 43 or quant == 63: gend + 1 else: gend
        alts := _rx_split_alts(inner)
        if quant == 42 or quant == 43:
            mut ai := 0
            while ai < list_size(alts):
                mut mid := pos
                if _rx_match_here(buf, ls, le, pos, alts[(ai)], 0, icase, mid) == 1 and mid > pos:
                    if _rx_match_here(buf, ls, le, mid, pat, pi, icase, end_pos) == 1:
                        return 1
                ai = ai + 1
            if quant == 42:
                return _rx_match_here(buf, ls, le, pos, pat, rest_pi, icase, end_pos)
            return 0
        elif quant == 63:
            mut ai := 0
            while ai < list_size(alts):
                mut mid := pos
                if _rx_match_here(buf, ls, le, pos, alts[(ai)], 0, icase, mid) == 1:
                    if _rx_match_here(buf, ls, le, mid, pat, rest_pi, icase, end_pos) == 1:
                        return 1
                ai = ai + 1
            return _rx_match_here(buf, ls, le, pos, pat, rest_pi, icase, end_pos)
        else:
            mut ai := 0
            while ai < list_size(alts):
                mut mid := pos
                if _rx_match_here(buf, ls, le, pos, alts[(ai)], 0, icase, mid) == 1:
                    if _rx_match_here(buf, ls, le, mid, pat, rest_pi, icase, end_pos) == 1:
                        return 1
                ai = ai + 1
            return 0

    aend := _rx_atom_end(pat, pi)
    quant := if aend < plen: byte_at(pat, aend) else: 0
    if quant == 42 or quant == 43 or quant == 63:
        rest_pi := aend + 1
        if quant == 63:
            if pos < le:
                mut dummy := 0
                if _rx_atom_match(pat, pi, ptr_read_u8(ptr_add(buf, pos)) & 255, icase, dummy) == 1:
                    if _rx_match_here(buf, ls, le, pos + 1, pat, rest_pi, icase, end_pos) == 1:
                        return 1
            return _rx_match_here(buf, ls, le, pos, pat, rest_pi, icase, end_pos)
        // Greedy * or +
        mut cur := pos
        mut dummy := 0
        while cur < le and _rx_atom_match(pat, pi, ptr_read_u8(ptr_add(buf, cur)) & 255, icase, dummy) == 1:
            cur = cur + 1
        min_pos := if quant == 43: pos + 1 else: pos
        while cur >= min_pos:
            if _rx_match_here(buf, ls, le, cur, pat, rest_pi, icase, end_pos) == 1:
                return 1
            cur = cur - 1
        return 0

    if pos < le:
        mut next_pi := pi
        if _rx_atom_match(pat, pi, ptr_read_u8(ptr_add(buf, pos)) & 255, icase, next_pi) == 1:
            return _rx_match_here(buf, ls, le, pos + 1, pat, next_pi, icase, end_pos)
    return 0

fn cg_find_regex_ptr(buf: ptr, ls: int, le: int, pat: string, icase: int, word_only: int, start_off: int, &m_start: int, &m_end: int) -> int:
    alts := _rx_split_alts(pat)
    if list_size(alts) > 1:
        mut best_s := le + 1
        mut best_e := le + 1
        mut ai := 0
        while ai < list_size(alts):
            mut ts := 0
            mut te := 0
            if cg_find_regex_ptr(buf, ls, le, alts[(ai)], icase, word_only, start_off, ts, te) == 1:
                if ts < best_s:
                    best_s = ts
                    best_e = te
            ai = ai + 1
        if best_s <= le:
            m_start = best_s
            m_end = best_e
            return 1
        return 0

    if len(pat) > 0 and byte_at(pat, 0) == 94:
        if start_off > ls:
            return 0
        mut ep := ls
        if _rx_match_here(buf, ls, le, ls, pat, 1, icase, ep) == 1:
            if word_only == 0 or ((ls == ls or cg_is_word_char(ptr_read_u8(ptr_add(buf, ls - 1)) & 255) == 0) and (ep == le or cg_is_word_char(ptr_read_u8(ptr_add(buf, ep)) & 255) == 0)):
                m_start = ls
                m_end = ep
                return 1
        return 0

    mut pos := start_off
    while pos <= le:
        mut ep := pos
        if _rx_match_here(buf, ls, le, pos, pat, 0, icase, ep) == 1:
            mut wok := 1
            if word_only == 1:
                if pos > ls and cg_is_word_char(ptr_read_u8(ptr_add(buf, pos - 1)) & 255) == 1:
                    wok = 0
                if ep < le and cg_is_word_char(ptr_read_u8(ptr_add(buf, ep)) & 255) == 1:
                    wok = 0
            if wok == 1:
                m_start = pos
                m_end = ep
                return 1
        pos = pos + 1
    return 0

fn cg_ptr_slice_str(buf: ptr, s: int, e: int) -> string:
    if e <= s:
        return ""
    return str_from_parts(ptr_add(buf, s), e - s)
