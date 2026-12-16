#pragma once
#include <cstdint>
#include <vector>

namespace pro_roto {

std::vector<uint8_t> refine_alpha_matte(
    const std::vector<uint8_t>& mask,
    int width,
    int height,
    float feather_amount
);

std::vector<uint8_t> extract_rim_glow(
    const std::vector<uint8_t>& refined_mask,
    int width,
    int height
);

}
