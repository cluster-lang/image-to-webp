// Pure-Cluster high-quality image downscaler (bilinear / area-box resampling).

import "src/image.cl"

fn img_resize_max_width(src: RawImage, max_w: int) -> RawImage:
    if src.ok == 0 or max_w <= 0 or src.width <= max_w:
        return src
    sw := src.width
    sh := src.height
    dw := max_w
    dh := (sh * dw + sw / 2) / sw
    if dh < 1:
        dh = 1
    dst := mem_alloc(dw * dh * 4)
    dy := 0
    while dy < dh:
        sy0 := dy * sh / dh
        sy1 := (dy + 1) * sh / dh
        if sy1 <= sy0:
            sy1 = sy0 + 1
        if sy1 > sh:
            sy1 = sh
        dx := 0
        while dx < dw:
            sx0 := dx * sw / dw
            sx1 := (dx + 1) * sw / dw
            if sx1 <= sx0:
                sx1 = sx0 + 1
            if sx1 > sw:
                sx1 = sw
            sr := 0
            sg := 0
            sb := 0
            sa := 0
            cnt := 0
            sy := sy0
            while sy < sy1:
                sx := sx0
                while sx < sx1:
                    o := (sy * sw + sx) * 4
                    sr = sr + ptr_read_u8(ptr_add(src.rgba, o))
                    sg = sg + ptr_read_u8(ptr_add(src.rgba, o + 1))
                    sb = sb + ptr_read_u8(ptr_add(src.rgba, o + 2))
                    sa = sa + ptr_read_u8(ptr_add(src.rgba, o + 3))
                    cnt = cnt + 1
                    sx = sx + 1
                sy = sy + 1
            if cnt < 1:
                cnt = 1
            half := cnt / 2
            img_px(dst, dy * dw + dx, (sr + half) / cnt, (sg + half) / cnt, (sb + half) / cnt, (sa + half) / cnt)
            dx = dx + 1
        dy = dy + 1
    mem_free(src.rgba)
    out := RawImage()
    out.ok = 1
    out.width = dw
    out.height = dh
    out.has_alpha = src.has_alpha
    out.rgba = dst
    out.exif_bytes = src.exif_bytes
    out.iccp_bytes = src.iccp_bytes
    out.xmp_bytes = src.xmp_bytes
    return out
