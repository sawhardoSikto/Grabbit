#include "Public/GBEncoderBridge.h"
#include <stddef.h>
#include "lame.h"
void *gb_mp3_new(void) {
    lame_t g = lame_init();
    if (!g) return NULL;
    if (lame_set_num_channels(g, 2) < 0 || lame_set_in_samplerate(g, 44100) < 0 ||
        lame_set_out_samplerate(g, 44100) < 0 || lame_set_brate(g, 192) < 0 ||
        lame_set_bWriteVbrTag(g, 0) < 0 || lame_init_params(g) < 0) {
        lame_close(g);
        return NULL;
    }
    return g;
}
int gb_mp3_encode(void *g, int16_t *pcm, int frames, uint8_t *out, int capacity) {
    return lame_encode_buffer_interleaved(g, pcm, frames, out, capacity);
}
int gb_mp3_flush(void *g, uint8_t *out, int capacity) {
    return lame_encode_flush(g, out, capacity);
}
void gb_mp3_close(void *g) { lame_close(g); }
