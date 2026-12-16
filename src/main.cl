// Entry point for cluster-image-to-webp (pure Cluster).

import "std/sysutil.cl"
import "src/options.cl"
import "src/pipeline.cl"
import "src/interactive.cl"

fn print_usage():
    put "cluster-image-to-webp (Cluster) - convert images to compressed WebP"
    put ""
    put "USAGE:"
    put "  cluster-image-to-webp                             Interactive wizard"
    put "  cluster-image-to-webp <input> [options]           Convert a file or folder"
    put "  cluster-image-to-webp <input> <output> [options]  Convert a file to output path"
    put ""
    put "INPUT:"
    put "  <input>                  Image file or folder (folders are scanned recursively)"
    put "  -o, --output <path>      Output file (single input; .webp added if missing) or output folder"
    put "  -r, --recursive          Recurse into subfolders (default for folders)"
    put "      --no-recursive       Only scan files directly inside the input folder"
    put ""
    put "COMPRESSION:"
    put "  -p, --preset <name>      lossless | best | high | balanced | small | tiny"
    put "                           (default: balanced)"
    put "  -q, --quality <0-100>    WebP quality (overrides preset quality)"
    put "  -l, --lossless           Lossless WebP (pixel-perfect, larger files)"
    put "  -m, --method <0-6>       Encoder effort: 0 fastest, 6 smallest/slowest"
    put "  -w, --width <px>         Resize to max width preserving aspect ratio (0 = keep)"
    put "      --resize <px>        Alias for --width"
    put ""
    put "OUTPUT:"
    put "  -f, --force              Overwrite existing .webp files (default: skip)"
    put "  -j, --json               Print a machine-readable JSON report"
    put "      --quiet              Suppress progress and summary (errors only)"
    put "      --no-color           Disable ANSI colors"
    put "      --dry-run            Show what would be converted without writing files"
    put "      --interactive        Force the interactive wizard"
    put "  -h, --help               Show this help message"
    put "  -V, --version            Show version"
    put ""
    put "PRESETS:"
    put "  lossless   pixel-perfect lossless WebP (largest, slowest)"
    put "  best       quality 95, method 6 (very high quality, slow)"
    put "  high       quality 88, method 5 (high quality)"
    put "  balanced   quality 80, method 4 (recommended)"
    put "  small      quality 65, method 4 (smaller files)"
    put "  tiny       quality 45, method 3 (smallest files, fast)"
    put ""
    put "SUPPORTED INPUTS:"
    put "  jpg, jpeg, png, webp, gif, bmp, tif, tiff, ico, ppm, pgm, pbm, pnm"
    put "  (100% pure Cluster native decoder + WebP VP8L/VP8 encoder; zero external dependencies.)"
    put ""
    put "EXAMPLES:"
    put "  cluster-image-to-webp photo.jpg"
    put "  cluster-image-to-webp photo.png -o photo.webp -p high -w 1600"
    put "  cluster-image-to-webp raw_images/ -o public/images -p balanced -r"
    put "  cluster-image-to-webp photo.jpg --preset lossless --force"
    put "  cluster-image-to-webp photo.jpg --json > report.json"
    put "  cluster-image-to-webp photo.jpg --dry-run"
    put ""
    put "EXIT CODES:"
    put "  0 success   1 conversion/runtime error   2 invalid arguments"

fn print_version():
    put "cluster-image-to-webp 1.0.0 (pure Cluster, single binary)"

fn main() -> int:
    if sys_arg_has("-h") == 1 or sys_arg_has("--help") == 1:
        print_usage()
        return 0
    if sys_arg_has("-V") == 1 or sys_arg_has("--version") == 1:
        print_version()
        return 0
    argc := sys_argc()
    if argc == 0:
        return in_run_wizard_with("", 0)

    o := Options()
    prc := opt_parse_args(o)
    if prc != 0:
        return prc
    if o.interactive == 1:
        return in_run_wizard_with(o.input, o.no_color)
    if o.input == "":
        if o.json == 1:
            put "Error: no input image or folder given"
            put "Run 'cluster-image-to-webp --help' for usage."
            return 2
        return in_run_wizard_with("", o.no_color)
    err := opt_validate(o)
    if err != "":
        put "Error: " + err
        put "Run 'cluster-image-to-webp --help' for usage."
        return 2
    opt_resolve(o)
    return pipe_run(o)
