#include "pro_native_ffi.hpp"
#include <cassert>
#include <cstdint>
#include <iostream>
#include <vector>

int main() {
    std::vector<uint8_t> mask = {
        0,   0,   0,   0,
        0, 255, 255,   0,
        0, 255, 255,   0,
        0,   0,   0,   0
    };
    std::vector<uint8_t> out(mask.size(), 0);

    int refined = pro_roto_refine(mask.data(), static_cast<int>(mask.size()), 4, 4, 0.0f, out.data(), static_cast<int>(out.size()));
    assert(refined == 16);
    assert(out == mask);

    int rim = pro_roto_rim_glow(mask.data(), static_cast<int>(mask.size()), 4, 4, out.data(), static_cast<int>(out.size()));
    assert(rim == 16);
    assert(out[5] == 255);
    assert(out[0] == 0);

    std::vector<uint8_t> frame = {100, 200, 150, 250};
    std::vector<uint8_t> canvas(16, 0);
    int extended = pro_outpaint_mirror(frame.data(), 4, 2, 2, 4, 4, canvas.data(), static_cast<int>(canvas.size()));
    assert(extended == 16);
    assert(canvas[1 * 4 + 1] == 100);
    assert(canvas[2 * 4 + 2] == 250);

    assert(pro_roto_refine(nullptr, 16, 4, 4, 0.0f, out.data(), 16) == -1);
    assert(pro_roto_refine(mask.data(), 15, 4, 4, 0.0f, out.data(), 16) == -1);
    assert(pro_roto_refine(mask.data(), 16, 4, 4, 0.0f, out.data(), 4) == -2);
    assert(pro_outpaint_mirror(frame.data(), 4, 2, 0, 4, 4, canvas.data(), 16) == -1);

    std::cout << "C++ Native FFI: all tests passed!" << std::endl;
    return 0;
}
