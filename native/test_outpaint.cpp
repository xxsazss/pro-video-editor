#include "outpaint_fill.hpp"
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    std::vector<uint8_t> frame = {100, 200, 150, 250};

    // Same-aspect enlargement: centre the source, mirror-extend the border.
    auto out = pro_outpaint::extend_canvas_mirror(frame, 2, 2, 4, 4);
    assert(out.size() == 16);
    assert(out[1 * 4 + 1] == 100);
    assert(out[2 * 4 + 2] == 250);
    assert(out[0] > 0 && out[0] < 250);

    // Aspect conversion (16:9 -> 9:16 style): destination smaller than the
    // source on one axis must crop, not fail.
    auto portrait = pro_outpaint::extend_canvas_mirror(frame, 2, 2, 2, 4);
    assert(portrait.size() == 8);
    assert(portrait[1 * 2 + 0] == frame[0 * 2 + 0]);
    assert(portrait[2 * 2 + 1] == frame[1 * 2 + 1]);

    auto landscape = pro_outpaint::extend_canvas_mirror(frame, 2, 2, 4, 2);
    assert(landscape.size() == 8);
    assert(landscape[0 * 4 + 1] == frame[0 * 2 + 0]);
    assert(landscape[1 * 4 + 2] == frame[1 * 2 + 1]);

    // A wide source squashed into a tall canvas keeps its centre pixels.
    std::vector<uint8_t> wide = {1, 2, 3, 4, 5, 6};
    auto rotated = pro_outpaint::extend_canvas_mirror(wide, 6, 1, 2, 4);
    assert(rotated.size() == 8);
    assert(rotated[1 * 2 + 0] == 3);
    assert(rotated[1 * 2 + 1] == 4);

    // Invalid input still yields an empty result instead of crashing.
    assert(pro_outpaint::extend_canvas_mirror(frame, 0, 2, 4, 4).empty());
    assert(pro_outpaint::extend_canvas_mirror(frame, 2, 2, 2, 2).size() == 4);

    std::cout << "C++ Outpaint Engine: all tests passed!" << std::endl;
    return 0;
}
