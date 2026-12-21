# cluster-image-to-webp

> **Status:** This project is under active development — new features will be continuously added over time, and it is **ready for testing and real-world use**.

> **OS Requirement:** **Debian 12/13 or Linux OS required** (macOS and Windows binaries will be added soon).
>
> **Project Status:** Work in Progress — actively developed and continuously adding new codecs, optimizations, and features.

**A 100% pure Cluster image-to-WebP converter — zero external encoder dependencies.**

Single native binary. Pure-Cluster VP8 (lossy with RDOQ trellis quantization & adaptive probabilities) and VP8L (lossless + animated WebP). Interactive compression wizard. Parallel multi-core folder batch conversion. Native image-header inspection. JSON reports. No `cwebp`, no `gif2webp`, no Python/Pillow, no Node.js.

```text
$ ./bin/cluster-image-to-webp
Cluster Image to WebP  v1.0.0 - pure Cluster

Image or folder path: photo.jpg
Compression preset:
  1) lossless   pixel-perfect lossless WebP (largest, slowest)
  2) best       quality 95, effort 6 (very high quality, slow)
  3) high       quality 88, effort 5 (high quality)
  4) balanced   quality 80, effort 4 (recommended)
  5) small      quality 65, effort 4 (smaller files)
  6) tiny       quality 45, effort 3 (smallest files, fast)
  custom        type q0-q100 (for example q72)

Choose [1-6 or q0-100] (default 4): 4
Max width in pixels (0 = keep original) [0]: 1600
Output file (blank = next to input):
Overwrite existing .webp files? [y/N]: n

[1/1] photo.jpg -> photo.webp  (JPEG 4000x3000)  2.4 MB -> 180.5 KB  (93% smaller)
Done: 1 converted, 0 skipped, 0 failed  (412 ms)
Storage: 2.4 MB -> 180.5 KB (93% smaller, 2.2 MB saved)
```

---

## Highlights

- **Interactive wizard** — run with no arguments; it asks for image/folder, compression preset or custom quality, max width, output path, and overwrite preference.
- **Compression control** — six presets (`lossless`, `best`, `high`, `balanced`, `small`, `tiny`), custom quality `0-100`, lossless mode, encoder effort `0-6`, and aspect-preserving max-width resize.
- **Any common image input** — Baseline & progressive (`SOF2`) JPEG (including Grayscale and CMYK/YCCK), 8/16-bit PNG (with alpha), static & animated GIF (to animated WebP), BMP, 8/16-bit uncompressed TIFF, and WebP.
- **CMS-ready metadata & orientation** — auto-rotates JPEG/TIFF pixels via EXIF `Orientation` (`1..8`) and preserves `ICCP`, `EXIF`, and `XMP` chunks inside `VP8X` containers.
- **Single file or parallel recursive folder batch** — forks up to 8 worker processes across CPU cores for folder batches (`>= 4` files), mirrors subfolders, adds automatic collision suffixes (`photo.webp`, `photo-2.webp`, ...), and skips existing files unless `--force`.
- **Native pure-Cluster image inspector** — reads PNG, JPEG, GIF, BMP, WebP (VP8/VP8L/VP8X), TIFF, ICO, PNM, and AVIF/HEIF headers directly in Cluster; no `identify`/`file` subprocess.
- **Machine-readable JSON report** — sizes, savings, dimensions, status and errors for CI pipelines.
- **Safe by default** — never upscales, never overwrites existing `.webp` without `--force`, refuses to overwrite the input file, removes partial outputs on failure, `--dry-run` preview.
- **Zero external codec dependencies** — all decoders and VP8/VP8L WebP encoders are implemented in pure Cluster; the compiled `bin/cluster-image-to-webp` binary only needs the bundled `lib/runtime/libcluster_rt.so`.
- **Self-contained tests** — pure Cluster unit tests plus 118 CLI integration assertions (verified with pixel decoding) and multi-backend build smoke tests in `tests/run_all.sh`.

---

## Standalone Usage

This repository is **100% standalone** on Debian 12/13 and Linux (x86_64). After cloning, you do **not** need the Cluster compiler, `cwebp`, Python, or any external libraries.

### What ships in the release folder

- `bin/cluster-image-to-webp` — standalone pure-Cluster binary
- `lib/runtime/libcluster_rt.so` — bundled runtime, loaded automatically via `$ORIGIN/../lib/runtime`

---

## How to Run on Different Operating Systems

### Debian 12/13 & Linux (x86_64)

Clone the repository and run the standalone binary directly:

```bash
git clone https://github.com/cluster-lang/image-to-webp.git
cd image-to-webp
./bin/cluster-image-to-webp
```

### Windows (via WSL2)

Run the included Linux binary directly inside **WSL2 (Ubuntu/Debian)** (native Windows `.exe` binary will be added soon):

```bash
wsl
git clone https://github.com/cluster-lang/image-to-webp.git
cd image-to-webp
./bin/cluster-image-to-webp /mnt/c/Users/<you>/Pictures -p balanced
```

### Android (Termux)

Native Android/ARM64 prebuilt binary will be added soon. On Termux today, you can run inside an x86_64/Debian PRoot environment (`proot-distro`) and grant storage access:

```bash
termux-setup-storage
pkg install -y proot-distro
proot-distro install debian
proot-distro login debian -- ./bin/cluster-image-to-webp ~/storage/dcim/Camera -o ~/storage/pictures/webp_out -p balanced
```

### macOS

Native macOS binary will be added soon.

---

## Quick start

Clone the repository and run the standalone binary directly — no compiler or external dependencies required on Debian 12/13 / Linux:

```bash
git clone https://github.com/cluster-lang/image-to-webp.git
cd image-to-webp

# Interactive mode (no arguments)
./bin/cluster-image-to-webp
```

### Single file

```bash
# default output next to input: photo.webp
./bin/cluster-image-to-webp photo.jpg

# explicit output, high quality preset, max width 1600
./bin/cluster-image-to-webp photo.png -o public/photo.webp -p high -w 1600

# lossless and overwrite existing output
./bin/cluster-image-to-webp logo.png -p lossless --force

# custom quality
./bin/cluster-image-to-webp photo.jpg -q 72
```

### Folder batch

```bash
# converts recursively, writes to sibling folder raw_images_webp/
./bin/cluster-image-to-webp raw_images/

# custom output folder (structure is mirrored)
./bin/cluster-image-to-webp raw_images/ -o public/images
```

### Automation

```bash
# machine-readable report
./bin/cluster-image-to-webp photo.jpg --json > report.json

# preview only, writes nothing
./bin/cluster-image-to-webp raw_images/ --dry-run

# silent success (errors only)
./bin/cluster-image-to-webp photo.jpg --quiet
```

---

## Presets and compression options

| Preset | Quality | Method | Lossless | Use case |
| --- | --- | --- | --- | --- |
| `lossless` | 100 | 6 | yes | Pixel-perfect archives, logos, screenshots |
| `best` | 95 | 6 | no | Maximum visual quality |
| `high` | 88 | 5 | no | High quality photos |
| `balanced` | 80 | 4 | no | Default; best general tradeoff |
| `small` | 65 | 4 | no | Smaller web assets |
| `tiny` | 45 | 3 | no | Smallest files, fast |

Flags override preset values:

- `-p, --preset <name>` — select preset
- `-q, --quality <0-100>` — override quality
- `-l, --lossless` — force lossless mode
- `-m, --method <0-6>` — encoder effort (`0` fastest → `6` smallest/slowest)
- `-w, --width <px>` / `--resize <px>` — max width; images narrower than the target are never upscaled
- `-r, --recursive` / `--no-recursive` — folder recursion (default: recursive)
- `-f, --force` — overwrite existing `.webp` files
- `-j, --json` — JSON report on stdout
- `--quiet` — suppress progress and summary
- `--no-color` — disable ANSI colors
- `--dry-run` — preview only
- `--interactive` — force the wizard (can prefill the input path)
- `-h, --help`, `-V, --version`

Output rules:

- Single file without `-o`: writes `<name>.webp` beside the input.
- Single file with `-o out` (no extension): `.webp` is appended automatically → `out.webp`; `-o out.png` becomes `out.webp`; existing `.webp` extension is preserved.
- Single `.webp` input without `-o`: writes `<name>-optimized.webp` so the source is preserved.
- Folder without `-o`: writes to sibling `<folder>_webp/`, preserving subfolders.
- Folder with `-o`: writes into that folder, preserving subfolders; output folder is excluded from scanning if it lives inside the input folder.
- Multiple inputs mapping to the same name get `-2`, `-3`, ... suffixes.
- Existing outputs are skipped unless `--force`.

---

## Roadmap (Work in Progress)

- Full 10-mode `B_PRED` (4x4 intra) stabilization, adaptive macroblock segmentation, and SharpYUV to close the remaining PSNR gap vs `libwebp`
- VP8L Predictor + Color Cache transforms for smaller lossless archives
- Native AVIF/HEIF intra-frame decoding
- Local drag-and-drop web UI using `std/http.cl` (single-binary web converter)
- Watch-folder mode and HTML before/after comparison reports
- Config file (`image-to-webp.toml`) and shell completions

---

## License

Free for all **non-commercial** use. Commercial use is not permitted without a separate license — contact **Mohammad Zaid (Cluster)**. See [LICENSE](LICENSE) for full terms.
