#include "pro_native_ffi.hpp"
#include "outpaint_fill.hpp"
#include "roto_refine.hpp"
#include <cstdint>
#include <vector>

namespace {

int copy_out(const std::vector<uint8_t>& result, uint8_t* out, int out_cap) {
    if (result.empty()) {
        return -1;
    }
    if (out == nullptr || out_cap < static_cast<int>(result.size())) {
        return -2;
    }
    for (size_t i = 0; i < result.size(); ++i) {
        out[i] = result[i];
    }
    return static_cast<int>(result.size());
}

bool dims_ok(int w, int h, int len) {
    if (w <= 0 || h <= 0 || len < 0) {
        return false;
    }
    int64_t expected = static_cast<int64_t>(w) * static_cast<int64_t>(h);
    return expected <= 2147483647LL && len == expected;
}

}

extern "C" int pro_roto_refine(const uint8_t* mask, int len, int width, int height, float feather, uint8_t* out, int out_cap) {
    if (mask == nullptr || !dims_ok(width, height, len)) {
        return -1;
    }
    std::vector<uint8_t> input(mask, mask + len);
    std::vector<uint8_t> result = pro_roto::refine_alpha_matte(input, width, height, feather);
    return copy_out(result, out, out_cap);
}

extern "C" int pro_roto_rim_glow(const uint8_t* mask, int len, int width, int height, uint8_t* out, int out_cap) {
    if (mask == nullptr || !dims_ok(width, height, len)) {
        return -1;
    }
    std::vector<uint8_t> input(mask, mask + len);
    std::vector<uint8_t> result = pro_roto::extract_rim_glow(input, width, height);
    return copy_out(result, out, out_cap);
}

extern "C" int pro_outpaint_mirror(const uint8_t* src, int len, int src_w, int src_h, int dst_w, int dst_h, uint8_t* out, int out_cap) {
    if (src == nullptr || !dims_ok(src_w, src_h, len) || dst_w <= 0 || dst_h <= 0) {
        return -1;
    }
    std::vector<uint8_t> input(src, src + len);
    std::vector<uint8_t> result = pro_outpaint::extend_canvas_mirror(input, src_w, src_h, dst_w, dst_h);
    return copy_out(result, out, out_cap);
}
