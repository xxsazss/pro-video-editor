#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

int pro_roto_refine(const uint8_t* mask, int len, int width, int height, float feather, uint8_t* out, int out_cap);
int pro_roto_rim_glow(const uint8_t* mask, int len, int width, int height, uint8_t* out, int out_cap);
int pro_outpaint_mirror(const uint8_t* src, int len, int src_w, int src_h, int dst_w, int dst_h, uint8_t* out, int out_cap);

#ifdef __cplusplus
}
#endif
