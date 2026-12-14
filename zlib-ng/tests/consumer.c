#include <string.h>
#include <zlib.h>

#if !defined(ZLIBNG_VERSION) || !defined(deflate)
#  error "Expected the bundled zlib-ng headers with symbol prefixing"
#endif

int
main(void)
{
    z_stream stream = {0};
    if (strcmp(zlibVersion(), ZLIB_VERSION) != 0)
        return 1;
    if (deflateInit(&stream, Z_DEFAULT_COMPRESSION) != Z_OK)
        return 1;
    return deflateEnd(&stream) != Z_OK;
}
