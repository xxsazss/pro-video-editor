#include "roto_refine.hpp"
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    std::vector<uint8_t> mask = {
        0,   0,   0,   0,
        0, 255, 255,   0,
        0, 255, 255,   0,
        0,   0,   0,   0
    };

    auto zero_feather = pro_roto::refine_alpha_matte(mask, 4, 4, 0.0f);
    assert(zero_feather == mask);

    auto soft = pro_roto::refine_alpha_matte(mask, 4, 4, 1.0f);
    assert(soft.size() == 16);
    assert(soft[0] > 0 && soft[0] < 255);

    auto rim = pro_roto::extract_rim_glow(mask, 4, 4);
    assert(rim[5] == 255);
    assert(rim[0] == 0);

    std::cout << "C++ Roto Edge Engine: 3/3 tests passed!" << std::endl;
    return 0;
}
