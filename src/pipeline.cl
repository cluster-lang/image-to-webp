// Conversion pipeline: single file and recursive folder batch conversion.

import "std/sysutil.cl"
import "std/sys.cl"
import "src/paths.cl"
import "src/options.cl"
import "src/files.cl"
import "src/inspect.cl"
import "src/encoder.cl"
import "src/report.cl"

extern fn fork() -> i32
extern fn waitpid(pid: i32, status: ptr, options: i32) -> i32
extern fn sysconf(name: i32) -> int
extern fn _exit(status: i32)

fn pipe_looks_like_dir_arg(path: string) -> int:
    if path == "":
        return 0
    if fs_is_dir(path) == 1:
        return 1
    n := string_length(path)
    if n > 0 and byte_at(path, n - 1) == 47:
        return 1
    return 0

fn pipe_default_dir_out(dir_input: string) -> string:
    return p_strip_trailing_slashes(dir_input) + "_webp"

fn pipe_ensure_webp_output(path: string) -> string:
    if path == "":
        return path
    ext := p_lower_ext(path)
    if ext == ".webp":
        return path
    if im_is_image_ext(path) == 1:
        return p_webp_preserve_dirs(path)
    return path + ".webp"

fn pipe_single_output(input: string, out_opt: string) -> string:
    if out_opt == "":
        d := p_dirname(input)
        cand := p_join(d, p_with_webp_ext(input))
        if cand == input:
            cand = p_join(d, p_stem(input) + "-optimized.webp")
        return cand
    if pipe_looks_like_dir_arg(out_opt) == 1:
        return p_join(p_strip_trailing_slashes(out_opt), p_with_webp_ext(input))
    return pipe_ensure_webp_output(p_abs_from_cwd(out_opt))

fn pipe_same_file(input_real: string, out_path: string) -> int:
    if out_path == input_real:
        return 1
    if file_exists(out_path) == 1:
        if fs_realpath(out_path) == input_real:
            return 1
    return 0

fn pipe_path_used(&used: vector[string], path: string) -> int:
    i := 0
    while i < list_size(used):
        if used[(i)] == path:
            return 1
        i = i + 1
    return 0

fn pipe_unique_out(out_path: string, &used: vector[string]) -> string:
    if pipe_path_used(used, out_path) == 0:
        list_push(used, out_path)
        return out_path
    d := p_dirname(out_path)
    base := p_basename(out_path)
    ext := p_extname(base)
    stem := p_strip_extname(base, ext)
    n := 2
    while 1 == 1:
        cand_name := stem + "-" + to_text(n) + ext
        cand := cand_name
        if d != "." and d != "":
            cand = p_join(d, cand_name)
        if pipe_path_used(used, cand) == 0:
            list_push(used, cand)
            return cand
        n = n + 1
    return out_path

fn pipe_fail(&o: Options, msg: string) -> int:
    if o.json == 1:
        return rpt_print_json_error(msg)
    put "Error: " + msg
    return 1

fn pipe_print_header(&o: Options, is_dir: int, backend: string, color: int):
    put rpt_bold("cluster-image-to-webp", color) + " " + rpt_dim("v1.0.0", color)
    kind := "file"
    if is_dir == 1:
        kind = "folder"
    put "Input: " + o.input + " (" + kind + ")"
    loss_txt := "no"
    if o.lossless == 1:
        loss_txt = "yes"
    width_txt := "original"
    if o.width > 0:
        width_txt = to_text(o.width) + "px max"
    put "Settings: preset=" + o.preset + ", quality=" + to_text(o.quality) + ", method=" + to_text(o.method) + ", lossless=" + loss_txt + ", width=" + width_txt
    put "Backend: " + backend
    if o.dry_run == 1:
        put rpt_yellow("DRY RUN: no files will be written", color)
    put ""

fn pipe_run(&o: Options) -> int:
    start_ms := sys_time_ms()
    cfg := enc_detect()
    has_cw := 1
    has_py := 0
    if o.input == "":
        return pipe_fail(o, "no input image or folder given")
    if file_exists(o.input) == 0:
        return pipe_fail(o, "input not found: " + o.input)

    input_real := fs_realpath(o.input)
    input := input_real
    if input == "":
        input = p_abs_from_cwd(o.input)

    is_dir := 0
    if fs_is_dir(input) == 1:
        is_dir = 1

    color := 0
    if o.no_color == 0 and o.json == 0:
        if sys_run("[ -t 1 ]") == 0:
            color = 1

    backend := rpt_backend_label(has_cw, has_py)
    s := Summary()
    files := vector[string]()
    used := vector[string]()
    out_dir := ""
    out_single := ""
    exclude := ""

    if is_dir == 1:
        if o.output == "":
            out_dir = pipe_default_dir_out(input)
        else:
            if file_exists(o.output) == 1 and fs_is_dir(o.output) == 0:
                return pipe_fail(o, "output path exists and is not a directory: " + o.output)
            out_dir = p_abs_from_cwd(o.output)
        if out_dir == "":
            out_dir = "/"
        if o.dry_run == 0:
            fs_mkdir_p(out_dir)
        if out_dir == input or p_starts_with(out_dir, input + "/") == 1:
            exclude = out_dir
        files = im_collect_images(input, exclude, o.recursive)
    else:
        out_single = pipe_single_output(input, o.output)
        if pipe_same_file(input, out_single) == 1:
            return pipe_fail(o, "output would overwrite the input image: " + input)
        out_parent := p_dirname(out_single)
        if o.dry_run == 0 and out_parent != "" and out_parent != ".":
            fs_mkdir_p(out_parent)
        files = im_collect_images(input, "", o.recursive)

    total := list_size(files)
    s.total = total

    if total == 0:
        elapsed_empty := sys_time_ms() - start_ms
        if elapsed_empty < 0:
            elapsed_empty = 0
        if o.json == 1:
            rpt_print_json(o, s, elapsed_empty, has_cw, has_py)
            return 0
        if o.quiet == 0:
            put "No supported images found in " + o.input
        return 0

    if o.json == 0 and o.quiet == 0:
        pipe_print_header(o, is_dir, backend, color)

    if is_dir == 1 and o.dry_run == 0 and total >= 4:
        ncpu := sysconf(84)
        if ncpu < 1: ncpu = 1
        if ncpu > 8: ncpu = 8
        if ncpu > total: ncpu = total
        if ncpu > 1:
            out_paths := vector[string]()
            in_labels := vector[string]()
            out_labels := vector[string]()
            in_sizes := vector[int]()
            do_flags := vector[int]()
            infos := vector[ImageInfo]()
            pi := 0
            while pi < total:
                file := files[(pi)]
                ib := p_file_size(file)
                if ib < 0: ib = 0
                info := image_inspect(file)
                rel := p_relative(file, input)
                if rel == file:
                    rel = p_basename(file)
                out_rel := p_webp_preserve_dirs(rel)
                op := pipe_unique_out(p_join(out_dir, out_rel), used)
                ol := p_relative(op, out_dir)
                df := 1
                if file_exists(op) == 1 and o.force == 0:
                    df = 0
                else:
                    parent := p_dirname(op)
                    if parent != "" and parent != "." and fs_is_dir(parent) == 0:
                        fs_mkdir_p(parent)
                list_push(out_paths, op)
                list_push(in_labels, rel)
                list_push(out_labels, ol)
                list_push(in_sizes, ib)
                list_push(do_flags, df)
                list_push(infos, info)
                pi = pi + 1

            pids := vector[i32]()
            wid := 0
            while wid < ncpu:
                pid := fork()
                if pid == 0:
                    wi := wid
                    while wi < total:
                        if do_flags[(wi)] == 1:
                            op := out_paths[(wi)]
                            if file_exists(op) == 1:
                                sys_posix_unlink(op)
                            cww := o.width
                            inf := infos[(wi)]
                            if o.width > 0 and inf.width > 0 and inf.width <= o.width:
                                cww = 0
                            rcw := enc_convert(files[(wi)], op, o.quality, o.method, o.lossless, cww, o.width, cfg)
                            if rcw != 0 and file_exists(op) == 1:
                                sys_posix_unlink(op)
                        wi = wi + ncpu
                    _exit(0)
                else:
                    list_push(pids, pid)
                wid = wid + 1

            st_buf := mem_alloc(8)
            wi2 := 0
            while wi2 < list_size(pids):
                if pids[(wi2)] > 0:
                    waitpid(pids[(wi2)], st_buf, 0)
                wi2 = wi2 + 1
            mem_free(st_buf)

            pi = 0
            while pi < total:
                file := files[(pi)]
                op := out_paths[(pi)]
                il := in_labels[(pi)]
                ol := out_labels[(pi)]
                ib := in_sizes[(pi)]
                info := infos[(pi)]
                idx_txt := "[" + to_text(pi + 1) + "/" + to_text(total) + "]"
                if do_flags[(pi)] == 0:
                    s.skipped = s.skipped + 1
                    s.add_entry(rpt_file_json(file, op, info.format, info.width, info.height, ib, 0, "skipped", "output exists"))
                    if o.json == 0 and o.quiet == 0:
                        put rpt_cyan(idx_txt, color) + " " + il + " -> " + ol + "  " + rpt_yellow("skipped (exists; use --force)", color)
                else:
                    ob := p_file_size(op)
                    if file_exists(op) == 0 or ob <= 0:
                        s.failed = s.failed + 1
                        err := "conversion failed (unsupported or corrupt image)"
                        s.add_entry(rpt_file_json(file, op, info.format, info.width, info.height, ib, 0, "failed", err))
                        if o.json == 0 and o.quiet == 0:
                            put rpt_cyan(idx_txt, color) + " " + il + "  " + rpt_red("FAILED: " + err, color)
                    else:
                        dims_txt := info.format
                        if info.width > 0 and info.height > 0:
                            dims_txt = dims_txt + " " + to_text(info.width) + "x" + to_text(info.height)
                        s.converted = s.converted + 1
                        s.input_bytes = s.input_bytes + ib
                        s.output_bytes = s.output_bytes + ob
                        s.add_entry(rpt_file_json(file, op, info.format, info.width, info.height, ib, ob, "converted", ""))
                        if o.json == 0 and o.quiet == 0:
                            saved_txt := rpt_saved_text(ib, ob)
                            put rpt_cyan(idx_txt, color) + " " + il + " -> " + ol + "  " + rpt_dim("(" + dims_txt + ")", color) + "  " + rpt_format_bytes(ib) + " -> " + rpt_format_bytes(ob) + "  " + rpt_green("(" + saved_txt + ")", color)
                pi = pi + 1
            total = 0

    i := 0
    while i < total:
        file := files[(i)]
        in_bytes := p_file_size(file)
        if in_bytes < 0:
            in_bytes = 0
        info := image_inspect(file)

        out_path := out_single
        in_label := p_basename(input)
        out_label := p_basename(out_single)
        if is_dir == 1:
            rel := p_relative(file, input)
            if rel == file:
                rel = p_basename(file)
            out_rel := p_webp_preserve_dirs(rel)
            out_path = p_join(out_dir, out_rel)
            out_path = pipe_unique_out(out_path, used)
            in_label = rel
            out_label = p_relative(out_path, out_dir)

        idx_txt := "[" + to_text(i + 1) + "/" + to_text(total) + "]"

        if file_exists(out_path) == 1 and o.force == 0:
            s.skipped = s.skipped + 1
            entry := rpt_file_json(file, out_path, info.format, info.width, info.height, in_bytes, 0, "skipped", "output exists")
            s.add_entry(entry)
            if o.json == 0 and o.quiet == 0:
                put rpt_cyan(idx_txt, color) + " " + in_label + " -> " + out_label + "  " + rpt_yellow("skipped (exists; use --force)", color)
            i = i + 1
            continue

        dims_txt := info.format
        if info.width > 0 and info.height > 0:
            dims_txt = dims_txt + " " + to_text(info.width) + "x" + to_text(info.height)

        if o.dry_run == 1:
            s.planned = s.planned + 1
            entry := rpt_file_json(file, out_path, info.format, info.width, info.height, in_bytes, 0, "planned", "")
            s.add_entry(entry)
            if o.json == 0 and o.quiet == 0:
                put rpt_cyan(idx_txt, color) + " " + in_label + " -> " + out_label + "  " + rpt_dim("(" + dims_txt + ", " + rpt_format_bytes(in_bytes) + ")", color) + "  " + rpt_yellow("would convert", color)
            i = i + 1
            continue

        parent := p_dirname(out_path)
        if parent != "" and parent != "." and fs_is_dir(parent) == 0:
            fs_mkdir_p(parent)

        cw_width := o.width
        if o.width > 0 and info.width > 0 and info.width <= o.width:
            cw_width = 0

        rc := enc_convert(file, out_path, o.quality, o.method, o.lossless, cw_width, o.width, cfg)
        if rc != 0:
            s.failed = s.failed + 1
            err := "conversion failed (unsupported or corrupt image)"
            entry := rpt_file_json(file, out_path, info.format, info.width, info.height, in_bytes, 0, "failed", err)
            s.add_entry(entry)
            if o.json == 0 and o.quiet == 0:
                put rpt_cyan(idx_txt, color) + " " + in_label + "  " + rpt_red("FAILED: " + err, color)
            i = i + 1
            continue

        out_bytes := p_file_size(out_path)
        if out_bytes < 0:
            out_bytes = 0
        s.converted = s.converted + 1
        s.input_bytes = s.input_bytes + in_bytes
        s.output_bytes = s.output_bytes + out_bytes
        entry := rpt_file_json(file, out_path, info.format, info.width, info.height, in_bytes, out_bytes, "converted", "")
        s.add_entry(entry)
        if o.json == 0 and o.quiet == 0:
            saved_txt := rpt_saved_text(in_bytes, out_bytes)
            line := rpt_cyan(idx_txt, color) + " " + in_label + " -> " + out_label + "  " + rpt_dim("(" + dims_txt + ")", color) + "  " + rpt_format_bytes(in_bytes) + " -> " + rpt_format_bytes(out_bytes) + "  " + rpt_green("(" + saved_txt + ")", color)
            put line
        i = i + 1

    elapsed := sys_time_ms() - start_ms
    if elapsed < 0:
        elapsed = 0

    if o.json == 1:
        rpt_print_json(o, s, elapsed, has_cw, has_py)
    elif o.quiet == 0:
        put ""
        if o.dry_run == 1:
            line := "Dry run: " + to_text(s.planned) + " planned, " + to_text(s.skipped) + " skipped, " + to_text(s.failed) + " failed"
            put rpt_bold(line, color) + "  " + rpt_dim("(" + to_text(elapsed) + " ms)", color)
        else:
            line := "Done: " + to_text(s.converted) + " converted, " + to_text(s.skipped) + " skipped, " + to_text(s.failed) + " failed"
            put rpt_bold(line, color) + "  " + rpt_dim("(" + to_text(elapsed) + " ms)", color)
        if s.input_bytes > 0 and s.output_bytes > 0:
            saved_bytes := s.input_bytes - s.output_bytes
            put "Storage: " + rpt_format_bytes(s.input_bytes) + " -> " + rpt_format_bytes(s.output_bytes) + " (" + rpt_saved_text(s.input_bytes, s.output_bytes) + ", " + rpt_format_bytes(saved_bytes) + " saved)"

    if s.failed > 0:
        return 1
    return 0
