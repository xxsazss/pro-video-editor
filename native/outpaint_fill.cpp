#include "outpaint_fill.hpp"
#include <algorithm>
#include <cstdlib>

namespace pro_outpaint {

std::vector<uint8_t> extend_canvas_mirror(
    const std::vector<uint8_t>& src,
    int src_w, int src_h,
    int dst_w, int dst_h
) {
    if (src_w <= 0 || src_h <= 0 || dst_w < src_w || dst_h < src_h ||
        static_cast<int>(src.size()) != src_w * src_h) {
        return {};
    }
    std::vector<uint8_t> dst(dst_w * dst_h, 0);
    int pad_x = (dst_w - src_w) / 2;
    int pad_y = (dst_h - src_h) / 2;

    for (int y = 0; y < dst_h; ++y) {
        int sy = y - pad_y;
        bool in_y = (sy >= 0 && sy < src_h);
        int my = in_y ? sy : (sy < 0 ? std::min(src_h - 1, -sy) : std::max(0, 2 * src_h - 1 - sy));
        for (int x = 0; x < dst_w; ++x) {
            int sx = x - pad_x;
            bool in_x = (sx >= 0 && sx < src_w);
            int mx = in_x ? sx : (sx < 0 ? std::min(src_w - 1, -sx) : std::max(0, 2 * src_w - 1 - sx));
            uint8_t val = src[my * src_w + mx];
            dst[y * dst_w + x] = (in_x && in_y) ? val : static_cast<uint8_t>(val * 0.7f);
        }
    }
    return dst;
}

}
