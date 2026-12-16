// Pure Cluster unit tests for image-to-webp core modules.

import "std/sysutil.cl"
import "src/paths.cl"
import "src/files.cl"
import "src/inspect.cl"
import "src/options.cl"
import "src/report.cl"

fn check_eq(label: string, got: string, want: string) -> int:
    if got != want:
        put "FAIL " + label + ": got [" + got + "] want [" + want + "]"
        return 1
    return 0

fn check_int(label: string, got: int, want: int) -> int:
    if got != want:
        put "FAIL " + label + ": got " + to_text(got) + " want " + to_text(want)
        return 1
    return 0

fn check_contains(label: string, hay: string, needle: string) -> int:
    if string_contains(hay, needle) == 0:
        put "FAIL " + label + ": [" + hay + "] does not contain [" + needle + "]"
        return 1
    return 0

fn fixture(name: string) -> string:
    return p_join(p_join(sys_cwd(), "tests/fixtures"), name)

fn check_fixture(label: string, name: string, format: string, w: int, h: int) -> int:
    info := image_inspect(fixture(name))
    fails := 0
    fails = fails + check_eq(label + " format", info.format, format)
    fails = fails + check_int(label + " width", info.width, w)
    fails = fails + check_int(label + " height", info.height, h)
    return fails

fn main() -> int:
    fails := 0

    // ---- Path helpers ----
    fails = fails + check_eq("basename file", p_basename("/a/b/photo.jpg"), "photo.jpg")
    fails = fails + check_eq("basename trailing slash", p_basename("/a/b/"), "b")
    fails = fails + check_eq("dirname file", p_dirname("/a/b/photo.jpg"), "/a/b")
    fails = fails + check_eq("dirname bare", p_dirname("photo.jpg"), ".")
    fails = fails + check_eq("extname lower", p_extname("photo.JPG"), ".JPG")
    fails = fails + check_eq("extname dotfile", p_extname(".hidden"), "")
    fails = fails + check_eq("strip ext", p_strip_extname("photo.jpg", ".jpg"), "photo")
    fails = fails + check_eq("stem nested", p_stem("/x/y/my.photo.png"), "my.photo")
    fails = fails + check_eq("webp ext", p_with_webp_ext("/x/photo.JPG"), "photo.webp")
    fails = fails + check_eq("webp preserve dirs", p_webp_preserve_dirs("sub/deep/photo.png"), "sub/deep/photo.webp")
    fails = fails + check_eq("webp preserve flat", p_webp_preserve_dirs("photo.png"), "photo.webp")
    fails = fails + check_eq("relative nested", p_relative("/root/sub/a.png", "/root"), "sub/a.png")
    fails = fails + check_eq("relative root", p_relative("/a/b.png", "/"), "a/b.png")
    fails = fails + check_eq("join normal", p_join("/a", "b"), "/a/b")
    fails = fails + check_eq("join trailing slash", p_join("/a/", "b"), "/a/b")
    fails = fails + check_int("is abs", p_is_abs("/tmp"), 1)
    fails = fails + check_int("not abs", p_is_abs("tmp"), 0)
    fails = fails + check_eq("strip trailing", p_strip_trailing_slashes("/a/b///"), "/a/b")
    fails = fails + check_eq("strip quotes single", p_strip_quotes("'/a/b c.png'"), "/a/b c.png")
    fails = fails + check_eq("strip quotes double", p_strip_quotes("\"/a/b c.png\""), "/a/b c.png")
    fails = fails + check_eq("strip quotes none", p_strip_quotes("/a/b.png"), "/a/b.png")
    fails = fails + check_eq("shell quote simple", p_shell_quote("abc"), "'abc'")
    fails = fails + check_eq("shell quote apostrophe", p_shell_quote("a'b"), "'a'\\''b'")
    fails = fails + check_eq("lower ext upper", p_lower_ext("/x/Photo.JPG"), ".jpg")

    // ---- Extension filter ----
    fails = fails + check_int("ext jpg", im_is_image_ext("/x/a.jpg"), 1)
    fails = fails + check_int("ext jpeg upper", im_is_image_ext("/x/a.JPEG"), 1)
    fails = fails + check_int("ext jpe", im_is_image_ext("/x/a.jpe"), 1)
    fails = fails + check_int("ext jfif", im_is_image_ext("/x/a.jfif"), 1)
    fails = fails + check_int("ext png", im_is_image_ext("/x/a.PNG"), 1)
    fails = fails + check_int("ext webp", im_is_image_ext("/x/a.webp"), 1)
    fails = fails + check_int("ext gif", im_is_image_ext("/x/a.gif"), 1)
    fails = fails + check_int("ext bmp", im_is_image_ext("/x/a.bmp"), 1)
    fails = fails + check_int("ext tiff", im_is_image_ext("/x/a.TIFF"), 1)
    fails = fails + check_int("ext ico", im_is_image_ext("/x/a.ico"), 1)
    fails = fails + check_int("ext ppm", im_is_image_ext("/x/a.ppm"), 1)
    fails = fails + check_int("ext pnm", im_is_image_ext("/x/a.pnm"), 1)
    fails = fails + check_int("ext reject txt", im_is_image_ext("/x/a.txt"), 0)
    fails = fails + check_int("ext reject svg", im_is_image_ext("/x/a.svg"), 0)
    fails = fails + check_int("ext reject avif", im_is_image_ext("/x/a.avif"), 0)
    fails = fails + check_int("ext reject heic", im_is_image_ext("/x/a.heic"), 0)
    fails = fails + check_int("ext reject noext", im_is_image_ext("/x/photo"), 0)

    // ---- Options, presets, validation ----
    fails = fails + check_eq("preset balanced quality", to_text(opt_preset_default_quality("balanced")), "80")
    fails = fails + check_eq("preset tiny quality", to_text(opt_preset_default_quality("tiny")), "45")
    fails = fails + check_eq("preset best method", to_text(opt_preset_method("best")), "6")
    fails = fails + check_eq("preset lossless flag", to_text(opt_preset_lossless("lossless")), "1")
    fails = fails + check_int("preset lossless valid", opt_preset_valid("lossless"), 1)
    fails = fails + check_int("preset custom valid", opt_preset_valid("custom"), 1)
    fails = fails + check_int("preset bogus invalid", opt_preset_valid("ultra"), 0)
    fails = fails + check_eq("menu 1", opt_preset_by_menu("1"), "lossless")
    fails = fails + check_eq("menu 6", opt_preset_by_menu("6"), "tiny")
    fails = fails + check_int("uint valid", opt_is_uint_string("123"), 1)
    fails = fails + check_int("uint empty", opt_is_uint_string(""), 0)
    fails = fails + check_int("uint negative", opt_is_uint_string("-1"), 0)
    fails = fails + check_int("uint alpha", opt_is_uint_string("12a"), 0)
    fails = fails + check_int("parse uint", opt_parse_uint("72"), 72)
    fails = fails + check_int("parse uint invalid", opt_parse_uint("x"), -1)

    o1 := Options()
    o1.preset = "tiny"
    opt_resolve(o1)
    fails = fails + check_int("resolve tiny q", o1.quality, 45)
    fails = fails + check_int("resolve tiny m", o1.method, 3)
    fails = fails + check_int("resolve tiny lossless", o1.lossless, 0)

    o2 := Options()
    o2.preset = "lossless"
    opt_resolve(o2)
    fails = fails + check_int("resolve lossless flag", o2.lossless, 1)
    fails = fails + check_int("resolve lossless m", o2.method, 6)

    o3 := Options()
    o3.input = "x.jpg"
    o3.preset = "balanced"
    o3.quality = 90
    fails = fails + check_eq("validate ok", opt_validate(o3), "")
    o3.preset = "nope"
    fails = fails + check_contains("validate bad preset", opt_validate(o3), "unknown preset")
    o3.preset = "balanced"
    o3.quality = 101
    fails = fails + check_contains("validate bad quality", opt_validate(o3), "quality must be")
    o3.quality = -1
    o3.method = 7
    fails = fails + check_contains("validate bad method", opt_validate(o3), "method must be")
    o3.method = -1
    o3.width = -2
    fails = fails + check_contains("validate bad width", opt_validate(o3), "width must be")
    o3.width = 0
    o3.input = ""
    fails = fails + check_contains("validate no input", opt_validate(o3), "no input image")

    // ---- Reporting helpers ----
    fails = fails + check_eq("fmt bytes 0", rpt_format_bytes(0), "0 B")
    fails = fails + check_eq("fmt bytes 512", rpt_format_bytes(512), "512 B")
    fails = fails + check_eq("fmt bytes 1024", rpt_format_bytes(1024), "1.0 KB")
    fails = fails + check_eq("fmt bytes 1536", rpt_format_bytes(1536), "1.5 KB")
    fails = fails + check_eq("fmt bytes mb", rpt_format_bytes(2621440), "2.5 MB")
    fails = fails + check_eq("fmt bytes gb", rpt_format_bytes(2147483648), "2.0 GB")
    fails = fails + check_int("saved pct 80", rpt_saved_percent(1000, 200), 80)
    fails = fails + check_eq("saved text smaller", rpt_saved_text(1000, 200), "80% smaller")
    fails = fails + check_eq("saved text larger", rpt_saved_text(1000, 1250), "25% larger")
    fails = fails + check_eq("saved text same", rpt_saved_text(1000, 1000), "same size")
    fails = fails + check_eq("json quote plain", rpt_json_quote("abc"), "\"abc\"")
    fails = fails + check_eq("json quote quote", rpt_json_quote("a\"b"), "\"a\\\"b\"")
    fails = fails + check_eq("json quote newline", rpt_json_quote("a\nb\tc"), "\"a\\nb\\tc\"")
    fails = fails + check_eq("json bool true", rpt_json_bool(1), "true")
    fails = fails + check_eq("json bool false", rpt_json_bool(0), "false")

    // Summary model method
    sum := Summary()
    sum.total = 2
    sum.add_entry("{\"a\":1}")
    sum.add_entry("{\"b\":2}")
    fails = fails + check_int("summary json count", sum.json_count, 2)
    fails = fails + check_contains("summary json join", sum.json_files, ",\n")

    // ---- Native image inspector against fixtures ----
    fails = fails + check_fixture("png", "sample.png", "PNG", 320, 240)
    fails = fails + check_fixture("jpg", "sample.jpg", "JPEG", 400, 300)
    fails = fails + check_fixture("gif", "sample.gif", "GIF", 120, 90)
    fails = fails + check_fixture("bmp", "sample.bmp", "BMP", 160, 120)
    fails = fails + check_fixture("webp", "sample.webp", "WebP", 200, 150)
    fails = fails + check_fixture("tiff", "sample.tiff", "TIFF", 140, 100)
    fails = fails + check_fixture("alpha png", "alpha.png", "PNG", 96, 72)

    probe := "/tmp/opencode/iw_unknown_probe.txt"
    file_write(probe, "not an image")
    uinfo := image_inspect(probe)
    sys_posix_unlink(probe)
    fails = fails + check_eq("unknown format", uinfo.format, "Unknown")
    fails = fails + check_int("unknown width", uinfo.width, 0)

    if fails == 0:
        put "ALL TEST_CORE TESTS PASSED"
        return 0
    put "TEST_CORE FAILURES: " + to_text(fails)
    return 1
