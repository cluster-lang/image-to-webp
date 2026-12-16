// Pure-Cluster image decoder + WebP encoder backend (zero external dependencies).

import "std/sysutil.cl"
import "src/paths.cl"
import "src/image.cl"
import "src/decpng.cl"
import "src/decjpg.cl"
import "src/decgif.cl"
import "src/decbmp.cl"
import "src/dectiff.cl"
import "src/decwebp.cl"
import "src/resize.cl"
import "src/encwebp.cl"

model EncoderCfg:
    cwebp_cmd: string := ""
    cwebp_avail: int := 1
    gif_cmd: string := ""
    gif_avail: int := 0
    pillow: int := 0

fn enc_detect() -> EncoderCfg:
    cfg := EncoderCfg()
    cfg.cwebp_avail = 1
    cfg.pillow = 0
    return cfg

fn enc_backend_label(has_cw: int, has_py: int) -> string:
    return "cluster-native (pure Cluster VP8/VP8L)"

fn enc_output_ok(out_path: string) -> int:
    if file_exists(out_path) == 0:
        return 0
    if p_file_size(out_path) <= 0:
        return 0
    return 1

fn enc_decode_any(path: string) -> RawImage:
    data := img_read_file(path)
    n := string_length(data)
    if n < 12:
        return img_fail("empty or unreadable image")
    b0 := byte_at(data, 0)
    b1 := byte_at(data, 1)
    if b0 == 137 and b1 == 80 and byte_at(data, 2) == 78 and byte_at(data, 3) == 71:
        return dec_png_bytes(data)
    if b0 == 255 and b1 == 216:
        return dec_jpg_bytes(data)
    if img_tag4(data, 0) == "GIF8":
        return dec_gif_bytes(data)
    if b0 == 66 and b1 == 77:
        return dec_bmp_bytes(data)
    if (b0 == 73 and b1 == 73 and img_u16le(data, 2) == 42) or (b0 == 77 and b1 == 77 and img_u16be(data, 2) == 42):
        return dec_tiff_bytes(data)
    if img_tag4(data, 0) == "RIFF" and img_tag4(data, 8) == "WEBP":
        return dec_webp_bytes(data)
    ext := p_lower_ext(path)
    if ext == ".png":
        return dec_png_bytes(data)
    if ext == ".jpg" or ext == ".jpeg":
        return dec_jpg_bytes(data)
    if ext == ".gif":
        return dec_gif_bytes(data)
    if ext == ".bmp":
        return dec_bmp_bytes(data)
    if ext == ".tif" or ext == ".tiff":
        return dec_tiff_bytes(data)
    if ext == ".webp":
        return dec_webp_bytes(data)
    return img_fail("unsupported image format")

fn enc_convert(path: string, out_path: string, quality: int, method: int, lossless: int, resize_w: int, max_width: int, &cfg: EncoderCfg) -> int:
    data := img_read_file(path)
    n := string_length(data)
    if n >= 14 and img_tag4(data, 0) == "GIF8":
        anim := dec_gif_anim_bytes(data)
        if anim.ok == 0:
            return 1
        nfr := list_size(anim.frame_rgbas)
        if nfr > 1:
            target_w := max_width
            if target_w <= 0 and resize_w > 0:
                target_w = resize_w
            cw := anim.width
            ch := anim.height
            frame_ptrs := vector[ptr]()
            frame_lens := vector[int]()
            frame_delays := vector[int]()
            fi := 0
            while fi < nfr:
                fim := RawImage()
                fim.ok = 1
                fim.width = anim.width
                fim.height = anim.height
                fim.has_alpha = anim.frame_alphas[(fi)]
                fim.rgba = anim.frame_rgbas[(fi)]
                if target_w > 0 and fim.width > target_w:
                    fim = img_resize_max_width(fim, target_w)
                cw = fim.width
                ch = fim.height
                fb := enc_vp8l_buf(fim, method)
                list_push(frame_ptrs, fb.data)
                list_push(frame_lens, fb.len)
                list_push(frame_delays, anim.frame_delays[(fi)])
                if fim.rgba != null:
                    mem_free(fim.rgba)
                fi = fi + 1
            rc_a := vp8_write_animated_webp(out_path, cw, ch, anim.has_alpha, anim.loop_count, frame_ptrs, frame_lens, frame_delays)
            fi = 0
            while fi < list_size(frame_ptrs):
                if frame_ptrs[(fi)] != null:
                    mem_free(frame_ptrs[(fi)])
                fi = fi + 1
            if rc_a == 0 and enc_output_ok(out_path) == 1:
                return 0
            sys_posix_unlink(out_path)
            return 1
        elif nfr == 1 and anim.frame_rgbas[(0)] != null:
            mem_free(anim.frame_rgbas[(0)])
    im := enc_decode_any(path)
    if im.ok == 0:
        return 1
    target_w := max_width
    if target_w <= 0 and resize_w > 0:
        target_w = resize_w
    if target_w > 0 and im.width > target_w:
        im = img_resize_max_width(im, target_w)
    rc := enc_write_webp(im, out_path, quality, method, lossless)
    if im.rgba != null:
        mem_free(im.rgba)
    if rc == 0 and enc_output_ok(out_path) == 1:
        return 0
    sys_posix_unlink(out_path)
    return 1
