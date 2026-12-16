#include "smc.h"
#include <string.h>

enum { KERNEL_INDEX_SMC = 2, CMD_READ_BYTES = 5, CMD_WRITE_BYTES = 6, CMD_READ_KEYINFO = 9 };

static io_connect_t conn = 0;

static uint32_t k2u(const char *k) { return (uint32_t)k[0] << 24 | (uint32_t)k[1] << 16 | (uint32_t)k[2] << 8 | (uint32_t)k[3]; }

bool smc_open(void) {
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return false;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS;
}

void smc_close(void) { if (conn) IOServiceClose(conn); conn = 0; }

static bool call(SMCParam *in, SMCParam *out) {
    size_t outSize = sizeof(SMCParam);
    kern_return_t kr = IOConnectCallStructMethod(conn, KERNEL_INDEX_SMC, in, sizeof(SMCParam), out, &outSize);
    return kr == KERN_SUCCESS && out->result == 0;
}

// A key's size and type never change, so each is asked for once. Halves the calls per read.
enum { CACHE_SIZE = 1024 };
static struct { uint32_t key; SMCKeyInfo info; } cache[CACHE_SIZE];

static bool keyinfo(const char *key, SMCKeyInfo *info) {
    uint32_t k = k2u(key);
    uint32_t slot = (k * 2654435761u) % CACHE_SIZE;
    for (int i = 0; i < 8; i++) {
        uint32_t s = (slot + i) % CACHE_SIZE;
        if (cache[s].key == k) { *info = cache[s].info; return true; }
        if (cache[s].key == 0) break;
    }
    SMCParam in = {0}, out = {0};
    in.key = k;
    in.data8 = CMD_READ_KEYINFO;
    if (!call(&in, &out)) return false;
    *info = out.keyInfo;
    for (int i = 0; i < 8; i++) {
        uint32_t s = (slot + i) % CACHE_SIZE;
        if (cache[s].key == 0) { cache[s].key = k; cache[s].info = out.keyInfo; break; }
    }
    return true;
}

bool smc_read(const char *key, char type[5], uint8_t buf[32], uint32_t *size) {
    SMCKeyInfo info;
    if (!keyinfo(key, &info)) return false;
    SMCParam in = {0}, out = {0};
    in.key = k2u(key);
    in.keyInfo.dataSize = info.dataSize;
    in.data8 = CMD_READ_BYTES;
    if (!call(&in, &out)) return false;
    if (type) { type[0] = info.dataType >> 24; type[1] = info.dataType >> 16; type[2] = info.dataType >> 8; type[3] = info.dataType; type[4] = 0; }
    memcpy(buf, out.bytes, 32);
    if (size) *size = info.dataSize;
    return true;
}

bool smc_write(const char *key, const uint8_t *data, uint32_t size) {
    SMCKeyInfo info;
    if (!keyinfo(key, &info) || info.dataSize != size) return false;
    SMCParam in = {0}, out = {0};
    in.key = k2u(key);
    in.data8 = CMD_WRITE_BYTES;
    in.keyInfo.dataSize = size;
    memcpy(in.bytes, data, size);
    return call(&in, &out);
}

bool smc_read_float(const char *key, float *v) {
    uint8_t b[32]; uint32_t n; char t[5];
    if (!smc_read(key, t, b, &n) || n != 4 || strcmp(t, "flt ") != 0) return false;
    memcpy(v, b, 4);
    return true;
}

bool smc_write_float(const char *key, float v) { return smc_write(key, (uint8_t *)&v, 4); }

bool smc_read_u8(const char *key, uint8_t *v) {
    uint8_t b[32]; uint32_t n;
    if (!smc_read(key, NULL, b, &n) || n != 1) return false;
    *v = b[0];
    return true;
}

bool smc_write_u8(const char *key, uint8_t v) { return smc_write(key, &v, 1); }

uint32_t smc_key_count(void) {
    uint8_t b[32]; uint32_t n;
    if (!smc_read("#KEY", NULL, b, &n) || n < 4) return 0;
    return (uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3];
}

bool smc_key_at(uint32_t index, char out[5]) {
    SMCParam in = {0}, res = {0};
    in.data8 = 8;  // READ_INDEX
    in.data32 = index;
    if (!call(&in, &res)) return false;
    out[0] = res.key >> 24; out[1] = res.key >> 16; out[2] = res.key >> 8; out[3] = res.key; out[4] = 0;
    return true;
}
