// CLI options, compression presets and validation for image-to-webp.

import "std/sysutil.cl"
import "src/paths.cl"

model Options:
    input: string := ""
    output: string := ""
    preset: string := "balanced"
    quality: int := -1
    method: int := -1
    lossless: int := -1
    width: int := 0
    force: int := 0
    json: int := 0
    quiet: int := 0
    no_color: int := 0
    dry_run: int := 0
    interactive: int := 0
    recursive: int := 1

fn opt_preset_valid(name: string) -> int:
    if name == "lossless" or name == "best" or name == "high":
        return 1
    if name == "balanced" or name == "small" or name == "tiny":
        return 1
    if name == "custom":
        return 1
    return 0

fn opt_preset_default_quality(name: string) -> int:
    if name == "lossless":
        return 100
    if name == "best":
        return 95
    if name == "high":
        return 88
    if name == "balanced":
        return 80
    if name == "small":
        return 65
    if name == "tiny":
        return 45
    return 80

fn opt_preset_method(name: string) -> int:
    if name == "lossless":
        return 6
    if name == "best":
        return 6
    if name == "high":
        return 5
    if name == "balanced":
        return 4
    if name == "small":
        return 4
    if name == "tiny":
        return 3
    return 4

fn opt_preset_lossless(name: string) -> int:
    if name == "lossless":
        return 1
    return 0

fn opt_preset_summary(name: string) -> string:
    if name == "lossless":
        return "pixel-perfect lossless WebP (largest, slowest)"
    if name == "best":
        return "quality 95, effort 6 (very high quality, slow)"
    if name == "high":
        return "quality 88, effort 5 (high quality)"
    if name == "balanced":
        return "quality 80, effort 4 (recommended)"
    if name == "small":
        return "quality 65, effort 4 (smaller files)"
    if name == "tiny":
        return "quality 45, effort 3 (smallest files, fast)"
    return "custom"

fn opt_preset_by_menu(choice: string) -> string:
    if choice == "1":
        return "lossless"
    if choice == "2":
        return "best"
    if choice == "3":
        return "high"
    if choice == "4":
        return "balanced"
    if choice == "5":
        return "small"
    if choice == "6":
        return "tiny"
    return "balanced"

fn opt_is_uint_string(s: string) -> int:
    n := string_length(s)
    if n == 0:
        return 0
    i := 0
    while i < n:
        b := byte_at(s, i)
        if b < 48 or b > 57:
            return 0
        i = i + 1
    return 1

fn opt_parse_uint(s: string) -> int:
    if opt_is_uint_string(s) == 0:
        return -1
    return to_int(s)

fn opt_resolve(&o: Options):
    if o.quality < 0:
        o.quality = opt_preset_default_quality(o.preset)
    if o.method < 0:
        o.method = opt_preset_method(o.preset)
    if o.lossless < 0:
        o.lossless = opt_preset_lossless(o.preset)

fn opt_validate(&o: Options) -> string:
    if opt_preset_valid(o.preset) == 0:
        return "unknown preset '" + o.preset + "' (choose: lossless, best, high, balanced, small, tiny)"
    if o.quality != -1 and (o.quality < 0 or o.quality > 100):
        return "quality must be between 0 and 100"
    if o.method != -1 and (o.method < 0 or o.method > 6):
        return "method must be between 0 and 6"
    if o.width < 0 or o.width > 200000:
        return "width must be between 0 and 200000"
    if o.lossless != -1 and o.lossless != 0 and o.lossless != 1:
        return "invalid lossless value"
    if o.interactive == 0 and o.input == "":
        return "no input image or folder given"
    return ""

fn opt_parse_error(msg: string) -> int:
    put "Error: " + msg
    put "Run 'cluster-image-to-webp --help' for usage."
    return 2

fn opt_parse_args(&o: Options) -> int:
    argc := sys_argc()
    i := 0
    pos_count := 0
    while i < argc:
        a := sys_arg(i)
        if a == "-h" or a == "--help":
            i = i + 1
        elif a == "-V" or a == "--version":
            i = i + 1
        elif a == "-o" or a == "--output":
            if i + 1 >= argc:
                return opt_parse_error("missing value for " + a)
            o.output = sys_arg(i + 1)
            i = i + 2
        elif p_starts_with(a, "--output=") == 1:
            o.output = substring(a, 9, string_length(a) - 9)
            i = i + 1
        elif a == "-p" or a == "--preset":
            if i + 1 >= argc:
                return opt_parse_error("missing value for " + a)
            o.preset = sys_arg(i + 1)
            i = i + 2
        elif p_starts_with(a, "--preset=") == 1:
            o.preset = substring(a, 9, string_length(a) - 9)
            i = i + 1
        elif a == "-q" or a == "--quality":
            if i + 1 >= argc:
                return opt_parse_error("missing value for " + a)
            qv := sys_arg(i + 1)
            q := opt_parse_uint(qv)
            if q < 0:
                return opt_parse_error("quality expects a number 0-100 (got '" + qv + "')")
            if q > 100:
                return opt_parse_error("quality must be between 0 and 100")
            o.quality = q
            i = i + 2
        elif p_starts_with(a, "--quality=") == 1:
            qv := substring(a, 10, string_length(a) - 10)
            q := opt_parse_uint(qv)
            if q < 0:
                return opt_parse_error("quality expects a number 0-100 (got '" + qv + "')")
            if q > 100:
                return opt_parse_error("quality must be between 0 and 100")
            o.quality = q
            i = i + 1
        elif a == "-l" or a == "--lossless":
            o.lossless = 1
            i = i + 1
        elif a == "-m" or a == "--method":
            if i + 1 >= argc:
                return opt_parse_error("missing value for " + a)
            mv := sys_arg(i + 1)
            m := opt_parse_uint(mv)
            if m < 0 or m > 6:
                return opt_parse_error("method expects a number 0-6 (got '" + mv + "')")
            o.method = m
            i = i + 2
        elif p_starts_with(a, "--method=") == 1:
            mv := substring(a, 9, string_length(a) - 9)
            m := opt_parse_uint(mv)
            if m < 0 or m > 6:
                return opt_parse_error("method expects a number 0-6 (got '" + mv + "')")
            o.method = m
            i = i + 1
        elif a == "-w" or a == "--width" or a == "--resize":
            if i + 1 >= argc:
                return opt_parse_error("missing value for " + a)
            wv := sys_arg(i + 1)
            w := opt_parse_uint(wv)
            if w < 0:
                return opt_parse_error("width expects a non-negative number (got '" + wv + "')")
            o.width = w
            i = i + 2
        elif p_starts_with(a, "--width=") == 1:
            wv := substring(a, 8, string_length(a) - 8)
            w := opt_parse_uint(wv)
            if w < 0:
                return opt_parse_error("width expects a non-negative number (got '" + wv + "')")
            o.width = w
            i = i + 1
        elif p_starts_with(a, "--resize=") == 1:
            wv := substring(a, 9, string_length(a) - 9)
            w := opt_parse_uint(wv)
            if w < 0:
                return opt_parse_error("resize expects a non-negative number (got '" + wv + "')")
            o.width = w
            i = i + 1
        elif a == "-f" or a == "--force":
            o.force = 1
            i = i + 1
        elif a == "-j" or a == "--json":
            o.json = 1
            i = i + 1
        elif a == "--quiet":
            o.quiet = 1
            i = i + 1
        elif a == "--no-color":
            o.no_color = 1
            i = i + 1
        elif a == "--dry-run":
            o.dry_run = 1
            i = i + 1
        elif a == "--interactive":
            o.interactive = 1
            i = i + 1
        elif a == "-r" or a == "--recursive":
            o.recursive = 1
            i = i + 1
        elif a == "--no-recursive":
            o.recursive = 0
            i = i + 1
        elif p_starts_with(a, "-") == 1 and a != "-":
            return opt_parse_error("unknown option '" + a + "'")
        else:
            if pos_count == 0:
                o.input = a
            elif pos_count == 1 and o.output == "":
                o.output = a
            else:
                return opt_parse_error("unexpected extra argument '" + a + "'")
            pos_count = pos_count + 1
            i = i + 1
    return 0
