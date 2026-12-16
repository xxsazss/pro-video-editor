#include "outpaint_fill.hpp"
#include <cassert>
#include <iostream>
#include <vector>

int main() {
    std::vector<uint8_t> frame = {100, 200, 150, 250};
    auto out = pro_outpaint::extend_canvas_mirror(frame, 2, 2, 4, 4);
    assert(out.size() == 16);
    assert(out[1 * 4 + 1] == 100);
    assert(out[2 * 4 + 2] == 250);
    assert(out[0] > 0 && out[0] < 250);
    std::cout << "C++ Outpaint Engine: 2/2 tests passed!" << std::endl;
    return 0;
}
