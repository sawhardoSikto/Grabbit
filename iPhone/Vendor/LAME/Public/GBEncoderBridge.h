#pragma once
#include <stdint.h>
void *gb_mp3_new(void);
int gb_mp3_encode(void *encoder, int16_t *pcm, int frames, uint8_t *output, int capacity);
int gb_mp3_flush(void *encoder, uint8_t *output, int capacity);
void gb_mp3_close(void *encoder);
