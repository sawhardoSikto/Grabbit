#pragma once
#include <stdint.h>
#include <stddef.h>
int gb_quarantine(int fd);
int gb_publish(const char *from, const char *to);
uint32_t gb_awake(void);
void gb_release(uint32_t assertion);
int gb_digest(int fd, int md5, unsigned char *out);
int gb_id(const void *bytes, size_t size, unsigned char *out);
#ifdef __linux__
typedef int (*gb_chunk)(void *, int, const unsigned char *, size_t);
int gb_https(const char *url, const char *headers, const char *ca, void *ctx, gb_chunk callback);
#endif
