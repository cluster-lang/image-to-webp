// Native image header inspector (pure Cluster).
// Detects common formats and reads width/height directly from file headers
// without spawning identify/file tools.

import "std/sysutil.cl"
import "src/paths.cl"

model ImageInfo:
    format: string
    width: int
    height: int

fn ins_read_header(path: string, max_bytes: int) -> string:
    fd := sys_posix_open_ro(path)
    if fd < 0:
        return ""
    buf := mem_alloc(max_bytes + 1)
    n := sys_posix_read(fd, buf, max_bytes)
    sys_posix_close(fd)
    out := ""
    if n > 0:
        out = str_from_parts(buf, n)
    mem_free(buf)
    return out

fn ins_u16_le(s: string, o: int) -> int:
    if o < 0 or o + 1 >= string_length(s):
        return 0
    return byte_at(s, o) + byte_at(s, o + 1) * 256

fn ins_u16_be(s: string, o: int) -> int:
    if o < 0 or o + 1 >= string_length(s):
        return 0
    return byte_at(s, o) * 256 + byte_at(s, o + 1)

fn ins_u24_le(s: string, o: int) -> int:
    if o < 0 or o + 2 >= string_length(s):
        return 0
    return byte_at(s, o) + byte_at(s, o + 1) * 256 + byte_at(s, o + 2) * 65536

fn ins_u32_le(s: string, o: int) -> int:
    if o < 0 or o + 3 >= string_length(s):
        return 0
    return byte_at(s, o) + byte_at(s, o + 1) * 256 + byte_at(s, o + 2) * 65536 + byte_at(s, o + 3) * 16777216

fn ins_u32_be(s: string, o: int) -> int:
    if o < 0 or o + 3 >= string_length(s):
        return 0
    return byte_at(s, o) * 16777216 + byte_at(s, o + 1) * 65536 + byte_at(s, o + 2) * 256 + byte_at(s, o + 3)

fn ins_i32_le(s: string, o: int) -> int:
    v := ins_u32_le(s, o)
    if v >= 2147483648:
        return v - 4294967296
    return v

fn ins_matches(s: string, o: int, lit: string) -> int:
    if o < 0 or o + string_length(lit) > string_length(s):
        return 0
    i := 0
    ln := string_length(lit)
    while i < ln:
        if byte_at(s, o + i) != byte_at(lit, i):
            return 0
        i = i + 1
    return 1

fn ins_is_png(s: string) -> int:
    if string_length(s) < 24:
        return 0
    if byte_at(s, 0) != 137 or byte_at(s, 1) != 80 or byte_at(s, 2) != 78 or byte_at(s, 3) != 71:
        return 0
    if byte_at(s, 4) != 13 or byte_at(s, 5) != 10 or byte_at(s, 6) != 26 or byte_at(s, 7) != 10:
        return 0
    return 1

fn ins_jpeg_info(s: string) -> ImageInfo:
    n := string_length(s)
    i := 2
    while i + 1 < n:
        if byte_at(s, i) != 255:
            i = i + 1
            continue
        while i < n and byte_at(s, i) == 255:
            i = i + 1
        if i >= n:
            break
        m := byte_at(s, i)
        i = i + 1
        if m == 0xD8 or m == 0xD9 or m == 0x01 or (m >= 0xD0 and m <= 0xD7):
            continue
        if i + 1 >= n:
            break
        seglen := ins_u16_be(s, i)
        if seglen < 2:
            break
        is_sof := 0
        if m >= 0xC0 and m <= 0xCF and m != 0xC4 and m != 0xC8 and m != 0xCC:
            is_sof = 1
        if is_sof == 1 and i + 6 < n:
            h := ins_u16_be(s, i + 3)
            w := ins_u16_be(s, i + 5)
            return ImageInfo("JPEG", w, h)
        i = i + seglen
    return ImageInfo("JPEG", 0, 0)

fn ins_webp_info(s: string) -> ImageInfo:
    n := string_length(s)
    if n < 30:
        return ImageInfo("WebP", 0, 0)
    kind := substring(s, 12, 4)
    if kind == "VP8 ":
        w := ins_u16_le(s, 26) & 16383
        h := ins_u16_le(s, 28) & 16383
        return ImageInfo("WebP", w, h)
    if kind == "VP8L":
        bits := ins_u32_le(s, 21)
        w := (bits & 16383) + 1
        h := ((bits >> 14) & 16383) + 1
        return ImageInfo("WebP", w, h)
    if kind == "VP8X":
        w := ins_u24_le(s, 24) + 1
        h := ins_u24_le(s, 27) + 1
        return ImageInfo("WebP", w, h)
    return ImageInfo("WebP", 0, 0)

fn ins_bmp_info(s: string) -> ImageInfo:
    if string_length(s) < 26:
        return ImageInfo("BMP", 0, 0)
    dib := ins_u32_le(s, 14)
    if dib == 12:
        w := ins_u16_le(s, 18)
        h := ins_u16_le(s, 20)
        return ImageInfo("BMP", w, h)
    w := ins_i32_le(s, 18)
    h := ins_i32_le(s, 22)
    if w < 0:
        w = -w
    if h < 0:
        h = -h
    return ImageInfo("BMP", w, h)

fn ins_ico_info(s: string) -> ImageInfo:
    if string_length(s) < 8:
        return ImageInfo("ICO", 0, 0)
    w := byte_at(s, 6)
    h := byte_at(s, 7)
    if w == 0:
        w = 256
    if h == 0:
        h = 256
    return ImageInfo("ICO", w, h)

fn ins_skip_pnm_space(s: string, start: int) -> int:
    n := string_length(s)
    i := start
    while i < n:
        b := byte_at(s, i)
        if b == 35:
            while i < n and byte_at(s, i) != 10:
                i = i + 1
        elif b == 32 or b == 9 or b == 10 or b == 13:
            i = i + 1
        else:
            break
    return i

fn ins_pnm_num(s: string, start: int) -> int:
    n := string_length(s)
    i := ins_skip_pnm_space(s, start)
    v := 0
    while i < n:
        b := byte_at(s, i)
        if b < 48 or b > 57:
            break
        v = v * 10 + (b - 48)
        i = i + 1
    return v

fn ins_pnm_info(s: string) -> ImageInfo:
    if string_length(s) < 4:
        return ImageInfo("PNM", 0, 0)
    magic := substring(s, 0, 2)
    if magic != "P6" and magic != "P5" and magic != "P3" and magic != "P2":
        return ImageInfo("PNM", 0, 0)
    n := string_length(s)
    i := ins_skip_pnm_space(s, 2)
    w := ins_pnm_num(s, i)
    # advance past first token
    while i < n and byte_at(s, i) >= 48 and byte_at(s, i) <= 57:
        i = i + 1
    i = ins_skip_pnm_space(s, i)
    h := ins_pnm_num(s, i)
    return ImageInfo("PNM", w, h)

fn ins_tiff_info(s: string) -> ImageInfo:
    n := string_length(s)
    if n < 8:
        return ImageInfo("TIFF", 0, 0)
    little := 1
    if byte_at(s, 0) == 73 and byte_at(s, 1) == 73:
        little = 1
    elif byte_at(s, 0) == 77 and byte_at(s, 1) == 77:
        little = 0
    else:
        return ImageInfo("TIFF", 0, 0)
    ifd := 0
    if little == 1:
        ifd = ins_u32_le(s, 4)
    else:
        ifd = ins_u32_be(s, 4)
    if ifd < 0 or ifd + 2 > n:
        return ImageInfo("TIFF", 0, 0)
    count := 0
    if little == 1:
        count = ins_u16_le(s, ifd)
    else:
        count = ins_u16_be(s, ifd)
    w := 0
    h := 0
    k := 0
    pos := ifd + 2
    while k < count and pos + 12 <= n:
        tag := 0
        typ := 0
        val := 0
        if little == 1:
            tag = ins_u16_le(s, pos)
            typ = ins_u16_le(s, pos + 2)
            if typ == 3:
                val = ins_u16_le(s, pos + 8)
            else:
                val = ins_u32_le(s, pos + 8)
        else:
            tag = ins_u16_be(s, pos)
            typ = ins_u16_be(s, pos + 2)
            if typ == 3:
                val = ins_u16_be(s, pos + 8)
            else:
                val = ins_u32_be(s, pos + 8)
        if tag == 256:
            w = val
        elif tag == 257:
            h = val
        pos = pos + 12
        k = k + 1
    return ImageInfo("TIFF", w, h)

fn image_inspect(path: string) -> ImageInfo:
    s := ins_read_header(path, 131072)
    n := string_length(s)
    if n == 0:
        return ImageInfo("Unknown", 0, 0)
    if ins_is_png(s) == 1:
        w := ins_u32_be(s, 16)
        h := ins_u32_be(s, 20)
        return ImageInfo("PNG", w, h)
    if n >= 6 and (substring(s, 0, 6) == "GIF87a" or substring(s, 0, 6) == "GIF89a"):
        w := ins_u16_le(s, 6)
        h := ins_u16_le(s, 8)
        return ImageInfo("GIF", w, h)
    if n >= 2 and byte_at(s, 0) == 255 and byte_at(s, 1) == 216:
        return ins_jpeg_info(s)
    if n >= 12 and substring(s, 0, 4) == "RIFF" and substring(s, 8, 4) == "WEBP":
        return ins_webp_info(s)
    if n >= 2 and byte_at(s, 0) == 66 and byte_at(s, 1) == 77:
        return ins_bmp_info(s)
    if n >= 4 and byte_at(s, 0) == 0 and byte_at(s, 1) == 0 and byte_at(s, 2) == 1 and byte_at(s, 3) == 0:
        return ins_ico_info(s)
    if n >= 4 and byte_at(s, 0) == 80 and (byte_at(s, 1) >= 49 and byte_at(s, 1) <= 54):
        return ins_pnm_info(s)
    if n >= 4 and ((byte_at(s, 0) == 73 and byte_at(s, 1) == 73) or (byte_at(s, 0) == 77 and byte_at(s, 1) == 77)):
        return ins_tiff_info(s)
    if n >= 12 and substring(s, 4, 4) == "ftyp":
        brand := substring(s, 8, 4)
        if brand == "avif" or brand == "avis":
            return ImageInfo("AVIF", 0, 0)
        if brand == "heic" or brand == "heix" or brand == "hevc" or brand == "mif1":
            return ImageInfo("HEIF", 0, 0)
    return ImageInfo("Unknown", 0, 0)
