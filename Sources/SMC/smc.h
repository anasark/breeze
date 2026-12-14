// Minimal AppleSMC access for reading and writing fan keys.
#pragma once
#include <IOKit/IOKitLib.h>
#include <stdint.h>
#include <stdbool.h>

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t  dataAttributes;
} SMCKeyInfo;

typedef struct {
    uint32_t key;
    struct { uint8_t major, minor, build, reserved; uint16_t release; } vers;
    struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } pLimit;
    SMCKeyInfo keyInfo;
    uint8_t  result;
    uint8_t  status;
    uint8_t  data8;
    uint32_t data32;
    uint8_t  bytes[32];
} SMCParam;

bool smc_open(void);
void smc_close(void);
// Reads a key; returns false if it does not exist. Fills type (4 chars + NUL) and raw bytes.
bool smc_read(const char *key, char type[5], uint8_t out[32], uint32_t *size);
bool smc_write(const char *key, const uint8_t *data, uint32_t size);
bool smc_read_float(const char *key, float *v);
bool smc_write_float(const char *key, float v);
bool smc_read_u8(const char *key, uint8_t *v);
bool smc_write_u8(const char *key, uint8_t v);
uint32_t smc_key_count(void);
// Writes the 4-char key at index into out (NUL-terminated). Returns false on error.
bool smc_key_at(uint32_t index, char out[5]);
