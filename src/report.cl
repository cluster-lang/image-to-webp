// Human-readable and JSON reporting helpers for image-to-webp.

import "src/options.cl"
import "src/paths.cl"

model Summary:
    total: int := 0
    converted: int := 0
    planned: int := 0
    skipped: int := 0
    failed: int := 0
    input_bytes: int := 0
    output_bytes: int := 0
    json_files: string := ""
    json_count: int := 0

    fn add_entry(& self, entry: string):
        if self.json_count > 0:
            self.json_files = self.json_files + ",\n"
        self.json_files = self.json_files + "    " + entry
        self.json_count = self.json_count + 1

fn rpt_esc() -> string:
    return chr(27)

fn rpt_color(text: string, code: string, enabled: int) -> string:
    if enabled == 0:
        return text
    return chr(27) + "[" + code + "m" + text + chr(27) + "[0m"

fn rpt_bold(text: string, enabled: int) -> string:
    return rpt_color(text, "1", enabled)

fn rpt_green(text: string, enabled: int) -> string:
    return rpt_color(text, "32", enabled)

fn rpt_cyan(text: string, enabled: int) -> string:
    return rpt_color(text, "36", enabled)

fn rpt_yellow(text: string, enabled: int) -> string:
    return rpt_color(text, "33", enabled)

fn rpt_red(text: string, enabled: int) -> string:
    return rpt_color(text, "31", enabled)

fn rpt_dim(text: string, enabled: int) -> string:
    return rpt_color(text, "2", enabled)

fn rpt_format_bytes(n: int) -> string:
    if n < 0:
        return "0 B"
    if n < 1024:
        return to_text(n) + " B"
    if n < 1048576:
        whole := n / 1024
        frac := (n % 1024) * 10 / 1024
        return to_text(whole) + "." + to_text(frac) + " KB"
    if n < 1073741824:
        whole := n / 1048576
        frac := (n % 1048576) * 10 / 1048576
        return to_text(whole) + "." + to_text(frac) + " MB"
    whole := n / 1073741824
    frac := (n % 1073741824) * 10 / 1073741824
    return to_text(whole) + "." + to_text(frac) + " GB"

fn rpt_saved_percent(orig: int, out: int) -> int:
    if orig <= 0 or out <= 0:
        return 0
    return (orig - out) * 100 / orig

fn rpt_saved_text(orig: int, out: int) -> string:
    pct := rpt_saved_percent(orig, out)
    if pct > 0:
        return to_text(pct) + "% smaller"
    if pct < 0:
        return to_text(-pct) + "% larger"
    return "same size"

fn rpt_json_quote(s: string) -> string:
    out := chr(34)
    i := 0
    n := string_length(s)
    while i < n:
        b := byte_at(s, i)
        if b == 34:
            out = out + chr(92) + chr(34)
        elif b == 92:
            out = out + chr(92) + chr(92)
        elif b == 10:
            out = out + chr(92) + "n"
        elif b == 13:
            out = out + chr(92) + "r"
        elif b == 9:
            out = out + chr(92) + "t"
        elif b < 32:
            out = out + chr(92) + "u00"
            h1 := (b >> 4) & 15
            h2 := b & 15
            if h1 < 10:
                out = out + chr(48 + h1)
            else:
                out = out + chr(87 + h1)
            if h2 < 10:
                out = out + chr(48 + h2)
            else:
                out = out + chr(87 + h2)
        else:
            out = out + chr(b)
        i = i + 1
    return out + chr(34)

fn rpt_json_bool(v: int) -> string:
    if v != 0:
        return "true"
    return "false"

fn rpt_file_json(input: string, output: string, format: string, width: int, height: int, in_bytes: int, out_bytes: int, status: string, error: string) -> string:
    saved := 0
    if in_bytes > 0 and out_bytes > 0:
        saved = rpt_saved_percent(in_bytes, out_bytes)
    entry := "{"
    entry = entry + "\"input\":" + rpt_json_quote(input) + ","
    entry = entry + "\"output\":" + rpt_json_quote(output) + ","
    entry = entry + "\"format\":" + rpt_json_quote(format) + ","
    entry = entry + "\"width\":" + to_text(width) + ","
    entry = entry + "\"height\":" + to_text(height) + ","
    entry = entry + "\"input_bytes\":" + to_text(in_bytes) + ","
    entry = entry + "\"output_bytes\":" + to_text(out_bytes) + ","
    entry = entry + "\"saved_percent\":" + to_text(saved) + ","
    entry = entry + "\"status\":" + rpt_json_quote(status) + ","
    entry = entry + "\"error\":" + rpt_json_quote(error)
    entry = entry + "}"
    return entry

fn rpt_print_json_error(msg: string) -> int:
    out := "{\n"
    out = out + "  \"tool\": \"cluster-image-to-webp\",\n"
    out = out + "  \"version\": \"1.0.0\",\n"
    out = out + "  \"ok\": false,\n"
    out = out + "  \"error\": " + rpt_json_quote(msg) + "\n"
    out = out + "}"
    put out
    return 1

fn rpt_print_json(&o: Options, &s: Summary, elapsed_ms: int, has_cw: int, has_py: int) -> int:
    saved_bytes := s.input_bytes - s.output_bytes
    saved_pct := 0
    if s.input_bytes > 0 and s.output_bytes > 0:
        saved_pct = rpt_saved_percent(s.input_bytes, s.output_bytes)
    ok := 1
    if s.failed > 0:
        ok = 0
    out := "{\n"
    out = out + "  \"tool\": \"cluster-image-to-webp\",\n"
    out = out + "  \"version\": \"1.0.0\",\n"
    out = out + "  \"ok\": " + rpt_json_bool(ok) + ",\n"
    out = out + "  \"dry_run\": " + rpt_json_bool(o.dry_run) + ",\n"
    out = out + "  \"settings\": {\n"
    out = out + "    \"preset\": " + rpt_json_quote(o.preset) + ",\n"
    out = out + "    \"quality\": " + to_text(o.quality) + ",\n"
    out = out + "    \"method\": " + to_text(o.method) + ",\n"
    out = out + "    \"lossless\": " + rpt_json_bool(o.lossless) + ",\n"
    out = out + "    \"max_width\": " + to_text(o.width) + ",\n"
    out = out + "    \"force\": " + rpt_json_bool(o.force) + ",\n"
    out = out + "    \"recursive\": " + rpt_json_bool(o.recursive) + ",\n"
    out = out + "    \"backend\": " + rpt_json_quote(rpt_backend_label(has_cw, has_py)) + "\n"
    out = out + "  },\n"
    out = out + "  \"summary\": {\n"
    out = out + "    \"total\": " + to_text(s.total) + ",\n"
    out = out + "    \"converted\": " + to_text(s.converted) + ",\n"
    out = out + "    \"planned\": " + to_text(s.planned) + ",\n"
    out = out + "    \"skipped\": " + to_text(s.skipped) + ",\n"
    out = out + "    \"failed\": " + to_text(s.failed) + ",\n"
    out = out + "    \"input_bytes\": " + to_text(s.input_bytes) + ",\n"
    out = out + "    \"output_bytes\": " + to_text(s.output_bytes) + ",\n"
    out = out + "    \"saved_bytes\": " + to_text(saved_bytes) + ",\n"
    out = out + "    \"saved_percent\": " + to_text(saved_pct) + ",\n"
    out = out + "    \"elapsed_ms\": " + to_text(elapsed_ms) + "\n"
    out = out + "  },\n"
    out = out + "  \"files\": [\n"
    if s.json_count > 0:
        out = out + s.json_files + "\n"
    out = out + "  ]\n"
    out = out + "}"
    put out
    return 0

fn rpt_backend_label(has_cw: int, has_py: int) -> string:
    return "cluster-native (pure Cluster VP8/VP8L)"
