// Pure-Cluster Fast Search Engine for cluster-grep (BMH Literal + Bounded Regex NFA w/ Captures + Streaming).

import std.strings

extern fn fopen(path: ptr, mode: ptr) -> ptr
extern fn fdopen(fd: i32, mode: ptr) -> ptr
extern fn fread(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fwrite(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fclose(fp: ptr) -> int
extern fn isatty(fd: i32) -> i32
extern fn clock() -> int

fn cg_lower_byte(b: int) -> int:
    if b >= 65 and b <= 90:
        return b + 32
    return b

fn cg_has_upper(s: string) -> int:
    mut i := 0
    n := len(s)
    while i < n:
        c := byte_at(s, i)
        if c >= 65 and c <= 90:
            return 1
        i = i + 1
    return 0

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
        if c == 46 or c == 42 or c == 43 or c == 63 or c == 94 or c == 36 or c == 91 or c == 93 or c == 40 or c == 41 or c == 123 or c == 125 or c == 124 or c == 92:
            return 1
        i = i + 1
    return 0

fn cg_read_file_ptr(path: string, max_bytes: int, &out_len: int, &ok: int, &too_big: int) -> ptr:
    too_big = 0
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
        if max_bytes > 0 and total > max_bytes:
            too_big = 1
            break
    if path != "-":
        fclose(fp)
    if too_big == 1:
        mem_free(buf)
        ok = 0
        out_len = 0
        return null
    out_len = total
    ok = 1
    return buf

fn cg_write_str_file(path: string, content: string) -> int:
    fp := fopen(str_cstr(path), str_cstr("wb"))
    if fp == null:
        return 0
    n := len(content)
    if n > 0:
        fwrite(str_cstr(content), 1, n, fp)
    fclose(fp)
    return 1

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

// --- Boyer-Moore-Horspool Literal Search on ptr line [ls, le) ---
fn cg_build_bmh_skip(pat: string, icase: int) -> vector[int]:
    plen := len(pat)
    skip := vector[int]()
    defv := if plen > 0: plen else: 1
    mut k := 0
    while k < 256:
        list_push(skip, defv)
        k = k + 1
    if plen > 1:
        mut i := 0
        while i < plen - 1:
            b := byte_at(pat, i)
            if icase == 1:
                lb := cg_lower_byte(b)
                skip[(lb)] = plen - 1 - i
                if lb >= 97 and lb <= 122:
                    skip[(lb - 32)] = plen - 1 - i
            else:
                skip[(b)] = plen - 1 - i
            i = i + 1
    return skip

fn cg_find_literal_bmh(buf: ptr, ls: int, le: int, pat: string, &skip: vector[int], icase: int, word_only: int, start_off: int, &m_start: int, &m_end: int) -> int:
    plen := len(pat)
    if plen == 0:
        if start_off <= le:
            m_start = start_off
            m_end = start_off
            return 1
        return 0
    if le - start_off < plen:
        return 0
    pstr := str_cstr(pat)
    mut i := start_off
    limit := le - plen
    last_idx := plen - 1
    p_last := if icase == 1: cg_lower_byte(ptr_read_u8(ptr_add(pstr, last_idx)) & 255) else: (ptr_read_u8(ptr_add(pstr, last_idx)) & 255)
    while i <= limit:
        tb_last := ptr_read_u8(ptr_add(buf, i + last_idx)) & 255
        cb_last := if icase == 1: cg_lower_byte(tb_last) else: tb_last
        if cb_last == p_last:
            mut j := 0
            mut ok := 1
            while j < last_idx:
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
        step := skip[(tb_last)]
        i = i + (if step > 0: step else: 1)
    return 0

// --- Bounded Regex Engine with Capture Groups $1..$9 & ReDoS Step Guard ---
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

fn _rx_atom_match(pat: string, pi: int, ch: int, icase: int, multiline: int, &next_pi: int) -> int:
    c := byte_at(pat, pi)
    if c == 46:
        next_pi = pi + 1
        if multiline == 1 and ch == 10:
            return 0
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
        if ec == 110:
            return if ch == 10: 1 else: 0
        if ec == 114:
            return if ch == 13: 1 else: 0
        if ec == 116:
            return if ch == 9: 1 else: 0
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

fn _rx_parse_quant(pat: string, qpos: int, &qmin: int, &qmax: int, &lazy: int, &rest_pi: int) -> int:
    plen := len(pat)
    if qpos >= plen:
        return 0
    q := byte_at(pat, qpos)
    if q == 42 or q == 43 or q == 63:
        qmin = if q == 43: 1 else: 0
        qmax = if q == 63: 1 else: 1000000
        mut next := qpos + 1
        lazy = 0
        if next < plen and byte_at(pat, next) == 63:
            lazy = 1
            next = next + 1
        rest_pi = next
        return 1
    if q == 123:
        mut i := qpos + 1
        mut m1 := 0
        mut has_m1 := 0
        while i < plen and byte_at(pat, i) >= 48 and byte_at(pat, i) <= 57:
            m1 = m1 * 10 + (byte_at(pat, i) - 48)
            has_m1 = 1
            i = i + 1
        if has_m1 == 0 or i >= plen:
            return 0
        if byte_at(pat, i) == 125:
            qmin = m1
            qmax = m1
            mut next := i + 1
            lazy = 0
            if next < plen and byte_at(pat, next) == 63:
                lazy = 1
                next = next + 1
            rest_pi = next
            return 1
        if byte_at(pat, i) == 44:
            i = i + 1
            mut m2 := 0
            mut has_m2 := 0
            while i < plen and byte_at(pat, i) >= 48 and byte_at(pat, i) <= 57:
                m2 = m2 * 10 + (byte_at(pat, i) - 48)
                has_m2 = 1
                i = i + 1
            if i < plen and byte_at(pat, i) == 125:
                qmin = m1
                qmax = if has_m2 == 1: m2 else: 1000000
                mut next := i + 1
                lazy = 0
                if next < plen and byte_at(pat, next) == 63:
                    lazy = 1
                    next = next + 1
                rest_pi = next
                return 1
    return 0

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

fn _rx_match_here(buf: ptr, ls: int, le: int, pos: int, pat: string, pi: int, icase: int, multiline: int, &cap_s: vector[int], &cap_e: vector[int], cap_idx: int, &steps: int, &end_pos: int) -> int:
    steps = steps + 1
    if steps > 200000:
        return 0
    plen := len(pat)
    if pi >= plen:
        end_pos = pos
        return 1
    c := byte_at(pat, pi)
    if c == 36 and pi + 1 == plen:
        if pos == le or (multiline == 1 and pos < le and (ptr_read_u8(ptr_add(buf, pos)) & 255) == 10):
            end_pos = pos
            return 1
        return 0
    if c == 92 and pi + 1 < plen and byte_at(pat, pi + 1) == 98:
        prev_w := if pos > ls: cg_is_word_char(ptr_read_u8(ptr_add(buf, pos - 1)) & 255) else: 0
        curr_w := if pos < le: cg_is_word_char(ptr_read_u8(ptr_add(buf, pos)) & 255) else: 0
        if prev_w != curr_w:
            return _rx_match_here(buf, ls, le, pos, pat, pi + 2, icase, multiline, cap_s, cap_e, cap_idx, steps, end_pos)
        return 0

    if c == 40:
        gend := _rx_atom_end(pat, pi)
        inner := if gend - pi >= 2: substring(pat, pi + 1, gend - pi - 2) else: ""
        mut qmin := 1
        mut qmax := 1
        mut lazy := 0
        mut rest_pi := gend
        has_q := _rx_parse_quant(pat, gend, qmin, qmax, lazy, rest_pi)
        alts := _rx_split_alts(inner)
        my_cap := cap_idx
        next_cap := if cap_idx < 9: cap_idx + 1 else: 9
        if has_q == 1:
            if qmin == 0 and lazy == 1:
                if _rx_match_here(buf, ls, le, pos, pat, rest_pi, icase, multiline, cap_s, cap_e, next_cap, steps, end_pos) == 1:
                    return 1
            mut ai := 0
            while ai < list_size(alts):
                mut mid := pos
                if _rx_match_here(buf, ls, le, pos, alts[(ai)], 0, icase, multiline, cap_s, cap_e, next_cap, steps, mid) == 1 and mid > pos:
                    if my_cap <= 9:
                        cap_s[(my_cap)] = pos
                        cap_e[(my_cap)] = mid
                    if qmax > 1:
                        if _rx_match_here(buf, ls, le, mid, pat, pi, icase, multiline, cap_s, cap_e, cap_idx, steps, end_pos) == 1:
                            return 1
                    if _rx_match_here(buf, ls, le, mid, pat, rest_pi, icase, multiline, cap_s, cap_e, next_cap, steps, end_pos) == 1:
                        return 1
                ai = ai + 1
            if qmin == 0 and lazy == 0:
                return _rx_match_here(buf, ls, le, pos, pat, rest_pi, icase, multiline, cap_s, cap_e, next_cap, steps, end_pos)
            return 0
        mut ai := 0
        while ai < list_size(alts):
            mut mid := pos
            if _rx_match_here(buf, ls, le, pos, alts[(ai)], 0, icase, multiline, cap_s, cap_e, next_cap, steps, mid) == 1:
                if my_cap <= 9:
                    cap_s[(my_cap)] = pos
                    cap_e[(my_cap)] = mid
                if _rx_match_here(buf, ls, le, mid, pat, rest_pi, icase, multiline, cap_s, cap_e, next_cap, steps, end_pos) == 1:
                    return 1
            ai = ai + 1
        return 0

    aend := _rx_atom_end(pat, pi)
    mut qmin := 1
    mut qmax := 1
    mut lazy := 0
    mut rest_pi := aend
    if _rx_parse_quant(pat, aend, qmin, qmax, lazy, rest_pi) == 1:
        mut cur := pos
        mut cnt := 0
        mut dummy := 0
        while cur < le and cnt < qmax and _rx_atom_match(pat, pi, ptr_read_u8(ptr_add(buf, cur)) & 255, icase, multiline, dummy) == 1:
            cur = cur + 1
            cnt = cnt + 1
        if cnt < qmin:
            return 0
        if lazy == 1:
            mut k := pos + qmin
            while k <= cur:
                if _rx_match_here(buf, ls, le, k, pat, rest_pi, icase, multiline, cap_s, cap_e, cap_idx, steps, end_pos) == 1:
                    return 1
                k = k + 1
            return 0
        mut k := cur
        min_k := pos + qmin
        while k >= min_k:
            if _rx_match_here(buf, ls, le, k, pat, rest_pi, icase, multiline, cap_s, cap_e, cap_idx, steps, end_pos) == 1:
                return 1
            k = k - 1
        return 0

    if pos < le:
        mut next_pi := pi
        if _rx_atom_match(pat, pi, ptr_read_u8(ptr_add(buf, pos)) & 255, icase, multiline, next_pi) == 1:
            return _rx_match_here(buf, ls, le, pos + 1, pat, next_pi, icase, multiline, cap_s, cap_e, cap_idx, steps, end_pos)
    return 0

fn cg_find_regex_caps(buf: ptr, ls: int, le: int, pat: string, icase: int, multiline: int, word_only: int, start_off: int, &m_start: int, &m_end: int, &cap_s: vector[int], &cap_e: vector[int]) -> int:
    mut ci := 0
    while ci < 10:
        cap_s[(ci)] = -1
        cap_e[(ci)] = -1
        ci = ci + 1
    alts := _rx_split_alts(pat)
    if list_size(alts) > 1:
        mut best_s := le + 1
        mut best_e := le + 1
        mut ai := 0
        while ai < list_size(alts):
            mut ts := 0
            mut te := 0
            tcs := vector[int]()
            tce := vector[int]()
            mut k := 0
            while k < 10:
                list_push(tcs, -1)
                list_push(tce, -1)
                k = k + 1
            if cg_find_regex_caps(buf, ls, le, alts[(ai)], icase, multiline, word_only, start_off, ts, te, tcs, tce) == 1:
                if ts < best_s:
                    best_s = ts
                    best_e = te
                    k = 0
                    while k < 10:
                        cap_s[(k)] = tcs[(k)]
                        cap_e[(k)] = tce[(k)]
                        k = k + 1
            ai = ai + 1
        if best_s <= le:
            m_start = best_s
            m_end = best_e
            cap_s[(0)] = best_s
            cap_e[(0)] = best_e
            return 1
        return 0

    if len(pat) > 0 and byte_at(pat, 0) == 94:
        mut pos := start_off
        while pos <= le:
            if pos == ls or (multiline == 1 and pos > ls and (ptr_read_u8(ptr_add(buf, pos - 1)) & 255) == 10):
                mut ep := pos
                mut steps := 0
                if _rx_match_here(buf, ls, le, pos, pat, 1, icase, multiline, cap_s, cap_e, 1, steps, ep) == 1:
                    if word_only == 0 or (ep == le or cg_is_word_char(ptr_read_u8(ptr_add(buf, ep)) & 255) == 0):
                        m_start = pos
                        m_end = ep
                        cap_s[(0)] = pos
                        cap_e[(0)] = ep
                        return 1
            if multiline == 0:
                break
            pos = pos + 1
        return 0

    mut pos := start_off
    while pos <= le:
        mut ep := pos
        mut steps := 0
        if _rx_match_here(buf, ls, le, pos, pat, 0, icase, multiline, cap_s, cap_e, 1, steps, ep) == 1:
            mut wok := 1
            if word_only == 1:
                if pos > ls and cg_is_word_char(ptr_read_u8(ptr_add(buf, pos - 1)) & 255) == 1:
                    wok = 0
                if ep < le and cg_is_word_char(ptr_read_u8(ptr_add(buf, ep)) & 255) == 1:
                    wok = 0
            if wok == 1:
                m_start = pos
                m_end = ep
                cap_s[(0)] = pos
                cap_e[(0)] = ep
                return 1
        pos = pos + 1
    return 0

fn cg_ptr_slice_str(buf: ptr, s: int, e: int) -> string:
    if e <= s:
        return ""
    return str_from_parts(ptr_add(buf, s), e - s)
