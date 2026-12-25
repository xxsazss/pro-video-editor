#include "outpaint_fill.hpp"
#include <algorithm>
#include <cstdlib>

namespace pro_outpaint {

namespace {

// Mirror an out-of-range coordinate back into [0, n-1].
// `extend_canvas_mirror` is used to grow a canvas (and to change aspect ratio),
// so coordinates outside the source are reflected instead of clamped.
inline int mirror_index(int i, int n) {
    if (n <= 0) return 0;
    const int period = 2 * n;
    int m = i % period;
    if (m < 0) m += period;
    return m < n ? m : period - 1 - m;
}

}  // namespace

std::vector<uint8_t> extend_canvas_mirror(
    const std::vector<uint8_t>& src,
    int src_w, int src_h,
    int dst_w, int dst_h) {
    if (src_w <= 0 || src_h <= 0 || dst_w <= 0 || dst_h <= 0 ||
        static_cast<int>(src.size()) != src_w * src_h) {
        return {};
    }
    std::vector<uint8_t> dst(dst_w * dst_h, 0);

    // Place the source at its native scale, centred in the destination. This
    // never stretches the subject: when the destination aspect differs, the
    // longer axis is cropped and the shorter axis is mirror-extended.
    const int off_x = (dst_w - src_w) / 2;
    const int off_y = (dst_h - src_h) / 2;

    for (int y = 0; y < dst_h; ++y) {
        const int sy = y - off_y;
        const bool in_y = (sy >= 0 && sy < src_h);
        const int my = mirror_index(sy, src_h);
        for (int x = 0; x < dst_w; ++x) {
            const int sx = x - off_x;
            const bool in_x = (sx >= 0 && sx < src_w);
            const int mx = mirror_index(sx, src_w);
            const uint8_t val = src[my * src_w + mx];
            // Dim the generated border so the fill reads as an extension.
            dst[y * dst_w + x] = (in_x && in_y) ? val : static_cast<uint8_t>(val * 0.7f);
        }
    }
    return dst;
}

}  // namespace pro_outpaint
