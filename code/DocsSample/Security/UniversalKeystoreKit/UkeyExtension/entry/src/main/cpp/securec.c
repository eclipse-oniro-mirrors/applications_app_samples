#include "securec.h"

errno_t memcpy_s(void *dest, size_t destMax, const void *src, size_t count)
{
    if (dest == NULL || src == NULL) {
        return -1;
    }
    if (count > destMax) {
        return -1;
    }
    if (memcpy(dest, src, count) == NULL) {
        return -1;
    }
    return EOK;
}

errno_t memset_s(void *dest, size_t destMax, int c, size_t count)
{
    if (dest == NULL) {
        return -1;
    }
    if (count > destMax) {
        return -1;
    }
    (void)memset(dest, c, count);
    return EOK;
}

errno_t strcpy_s(char *dest, size_t destMax, const char *src)
{
    size_t len;
    if (dest == NULL || src == NULL) {
        return -1;
    }
    len = strlen(src);
    if (len + 1 > destMax) {
        return -1;
    }
    if (strcpy(dest, src) == NULL) {
        return -1;
    }
    return EOK;
}

errno_t strncpy_s(char *dest, size_t destMax, const char *src, size_t count)
{
    if (dest == NULL || src == NULL) {
        return -1;
    }
    if (count > destMax) {
        return -1;
    }
    if (strncpy(dest, src, count) == NULL) {
        return -1;
    }
    return EOK;
}

errno_t strcat_s(char *dest, size_t destMax, const char *src)
{
    size_t destLen;
    size_t srcLen;
    if (dest == NULL || src == NULL) {
        return -1;
    }
    destLen = strlen(dest);
    srcLen = strlen(src);
    if (destLen + srcLen + 1 > destMax) {
        return -1;
    }
    if (strcat(dest, src) == NULL) {
        return -1;
    }
    return EOK;
}

errno_t strncat_s(char *dest, size_t destMax, const char *src, size_t count)
{
    size_t destLen;
    if (dest == NULL || src == NULL) {
        return -1;
    }
    destLen = strlen(dest);
    if (destLen + count + 1 > destMax) {
        return -1;
    }
    if (strncat(dest, src, count) == NULL) {
        return -1;
    }
    return EOK;
}
