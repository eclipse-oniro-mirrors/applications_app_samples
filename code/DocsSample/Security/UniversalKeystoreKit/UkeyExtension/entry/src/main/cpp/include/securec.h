#ifndef SECUREC_H
#define SECUREC_H

#include <stddef.h>
#include <string.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef SECUREC_OK
#define SECUREC_OK 0
#endif
#ifndef EOK
#define EOK 0
#endif

typedef int errno_t;

errno_t memcpy_s(void *dest, size_t destMax, const void *src, size_t count);
errno_t memset_s(void *dest, size_t destMax, int c, size_t count);
errno_t strcpy_s(char *dest, size_t destMax, const char *src);
errno_t strncpy_s(char *dest, size_t destMax, const char *src, size_t count);
errno_t strcat_s(char *dest, size_t destMax, const char *src);
errno_t strncat_s(char *dest, size_t destMax, const char *src, size_t count);

#ifdef __cplusplus
}
#endif

#endif /* SECUREC_H */
