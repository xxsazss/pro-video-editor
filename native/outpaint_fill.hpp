#pragma once
#include <cstdint>
#include <vector>

namespace pro_outpaint {
std::vector<uint8_t> extend_canvas_mirror(
    const std::vector<uint8_t>& src,
    int src_w, int src_h,
    int dst_w, int dst_h
);
}
