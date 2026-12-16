// Interactive wizard: asks for image path, compression preset/quality,
// max width, output destination and overwrite preference.

import "std/sysutil.cl"
import "std/strings.zk"
import "src/paths.cl"
import "src/options.cl"
import "src/report.cl"
import "src/pipeline.cl"

fn in_raw(s: string):
    n := string_length(s)
    if n == 0:
        return
    buf := mem_alloc(n + 1)
    i := 0
    while i < n:
        ptr_write_u8(ptr_add(buf, i), byte_at(s, i))
        i = i + 1
    sys_posix_write(1, buf, n)
    mem_free(buf)

fn in_read_line() -> string:
    out := ""
    one := mem_alloc(1)
    while 1 == 1:
        n := sys_posix_read(0, one, 1)
        if n <= 0:
            break
        b := ptr_read_u8(one)
        if b == 10:
            break
        if b != 13:
            out = out + chr(b)
    mem_free(one)
    return out

fn in_prompt(label: string) -> string:
    in_raw(label)
    return sys_str_trim(in_read_line())

fn in_run_wizard_with(start_input: string, no_color: int) -> int:
    tty := 0
    if no_color == 0 and sys_run("[ -t 1 ]") == 0:
        tty = 1

    in_raw("\n" + rpt_bold("Cluster Image to WebP", tty) + "  " + rpt_dim("v1.0.0 - pure Cluster", tty) + "\n\n")

    input := ""
    use_start := 0
    if start_input != "":
        sp := p_strip_quotes(sys_str_trim(start_input))
        sp = p_expand_home(sp)
        if fs_is_dir(sp) == 1 or file_exists(sp) == 1:
            input = sp
            use_start = 1
            in_raw("Using input: " + input + "\n")

    while use_start == 0:
        raw := in_prompt("Image or folder path: ")
        p := sys_str_trim(raw)
        if p == "":
            in_raw("Cancelled.\n")
            return 0
        p = p_strip_quotes(p)
        p = p_expand_home(p)
        if fs_is_dir(p) == 1 or file_exists(p) == 1:
            input = p
            break
        in_raw(rpt_red("Path not found: ", tty) + p + "\n")

    is_dir := fs_is_dir(input)
    in_raw("\n" + rpt_bold("Compression preset:", tty) + "\n")
    in_raw("  1) lossless   pixel-perfect lossless WebP (largest, slowest)\n")
    in_raw("  2) best       quality 95, effort 6 (very high quality, slow)\n")
    in_raw("  3) high       quality 88, effort 5 (high quality)\n")
    in_raw("  4) balanced   quality 80, effort 4 (recommended)\n")
    in_raw("  5) small      quality 65, effort 4 (smaller files)\n")
    in_raw("  6) tiny       quality 45, effort 3 (smallest files, fast)\n")
    in_raw("  custom        type q0-q100 (for example q72)\n\n")

    preset := "balanced"
    quality := -1
    method := -1
    lossless := -1

    while 1 == 1:
        ch := in_prompt("Choose [1-6 or q0-100] (default 4): ")
        c := str_to_lower(sys_str_trim(ch))
        if c == "" or c == "4":
            preset = "balanced"
            break
        elif c == "1" or c == "2" or c == "3" or c == "5" or c == "6":
            preset = opt_preset_by_menu(c)
            break
        elif p_starts_with(c, "q") == 1:
            rest := substring(c, 1, string_length(c) - 1)
            q := opt_parse_uint(rest)
            if q >= 0 and q <= 100:
                preset = "custom"
                quality = q
                method = 4
                lossless = 0
                break
            in_raw("Invalid quality. Use q0-q100, for example q72.\n")
        elif opt_is_uint_string(c) == 1:
            q := opt_parse_uint(c)
            if q >= 0 and q <= 100 and (q > 6 or q == 0):
                preset = "custom"
                quality = q
                method = 4
                lossless = 0
                break
            in_raw("Invalid choice. Use 1-6 for presets, or q0-100 for custom quality.\n")
        else:
            in_raw("Invalid choice. Use 1-6 for presets, or q0-100 for custom quality.\n")

    if preset == "custom":
        in_raw("Selected: custom quality=" + to_text(quality) + ", method=4 (lossy)\n")
    else:
        in_raw("Selected: " + preset + " - " + opt_preset_summary(preset) + "\n")

    width := 0
    while 1 == 1:
        raw := in_prompt("Max width in pixels (0 = keep original) [0]: ")
        if raw == "":
            width = 0
            break
        w := opt_parse_uint(sys_str_trim(raw))
        if w >= 0 and w <= 200000:
            width = w
            break
        in_raw("Invalid width. Enter 0 or a positive number.\n")

    out := ""
    if is_dir == 1:
        default_out := p_strip_trailing_slashes(input) + "_webp"
        raw := in_prompt("Output folder (blank = " + default_out + "): ")
        otrim := sys_str_trim(raw)
        if otrim != "":
            out = p_strip_quotes(p_expand_home(otrim))
    else:
        raw := in_prompt("Output file (blank = next to input; .webp added automatically): ")
        otrim := sys_str_trim(raw)
        if otrim != "":
            out = p_strip_quotes(p_expand_home(otrim))

    force := 0
    ans := str_to_lower(in_prompt("Overwrite existing .webp files? [y/N]: "))
    if ans == "y" or ans == "yes" or ans == "1":
        force = 1

    o := Options()
    o.input = input
    o.output = out
    o.preset = preset
    o.quality = quality
    o.method = method
    o.lossless = lossless
    o.width = width
    o.force = force
    o.interactive = 1
    o.no_color = no_color
    o.recursive = 1
    opt_resolve(o)

    in_raw("\n")
    return pipe_run(o)
