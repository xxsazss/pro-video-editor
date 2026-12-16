#include "roto_refine.hpp"
#include <algorithm>
#include <cmath>

namespace pro_roto {

std::vector<uint8_t> refine_alpha_matte(
    const std::vector<uint8_t>& mask,
    int width,
    int height,
    float feather_amount
) {
    if (width <= 0 || height <= 0 || static_cast<int>(mask.size()) != width * height) {
        return {};
    }
    float f = std::clamp(feather_amount, 0.0f, 1.0f);
    std::vector<uint8_t> out(width * height, 0);

    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            int sum = 0;
            int count = 0;
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    int ny = y + dy;
                    int nx = x + dx;
                    if (ny >= 0 && ny < height && nx >= 0 && nx < width) {
                        sum += mask[ny * width + nx];
                        ++count;
                    }
                }
            }
            float avg = static_cast<float>(sum) / static_cast<float>(count);
            float orig = static_cast<float>(mask[y * width + x]);
            float blended = orig * (1.0f - f) + avg * f;
            out[y * width + x] = static_cast<uint8_t>(std::clamp(std::round(blended), 0.0f, 255.0f));
        }
    }
    return out;
}

std::vector<uint8_t> extract_rim_glow(
    const std::vector<uint8_t>& refined_mask,
    int width,
    int height
) {
    if (width <= 0 || height <= 0 || static_cast<int>(refined_mask.size()) != width * height) {
        return {};
    }
    std::vector<uint8_t> rim(width * height, 0);
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            uint8_t center = refined_mask[y * width + x];
            if (center < 128) continue;
            bool near_edge = false;
            for (int dy = -1; dy <= 1 && !near_edge; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    int ny = y + dy;
                    int nx = x + dx;
                    if (ny < 0 || ny >= height || nx < 0 || nx >= width ||
                        refined_mask[ny * width + nx] < 128) {
                        near_edge = true;
                        break;
                    }
                }
            }
            rim[y * width + x] = near_edge ? 255 : 0;
        }
    }
    return rim;
}

}
