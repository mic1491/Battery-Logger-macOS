#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <stdint.h>
#include <string.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } SMCVersion;
typedef struct { uint16_t version, length; uint32_t cpuLimit, gpuLimit, memoryLimit; } SMCPowerLimits;
typedef struct { uint32_t size, type; uint8_t attributes; } SMCKeyInfo;
typedef struct {
    uint32_t key;
    SMCVersion version;
    SMCPowerLimits limits;
    SMCKeyInfo keyInfo;
    uint8_t result, status, command;
    uint32_t data32;
    uint8_t bytes[32];
} SMCRequest;

static uint32_t fourcc(const char key[4]) {
    return ((uint32_t)(uint8_t)key[0] << 24) | ((uint32_t)(uint8_t)key[1] << 16) |
           ((uint32_t)(uint8_t)key[2] << 8) | (uint8_t)key[3];
}

static kern_return_t call_smc(io_connect_t connection, SMCRequest *input, SMCRequest *output) {
    size_t outputSize = sizeof(*output);
    return IOConnectCallStructMethod(connection, 2, input, sizeof(*input), output, &outputSize);
}

static int open_smc(io_connect_t *connection) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, connection);
    IOObjectRelease(service);
    return result == KERN_SUCCESS ? 1 : 0;
}

static int read_key_info(io_connect_t conn, const char key[4], SMCKeyInfo *infoOut) {
    SMCRequest input = {0}, output = {0};
    input.key = fourcc(key);
    input.command = 9; /* read key metadata */
    kern_return_t res = call_smc(conn, &input, &output);
    if (res == KERN_SUCCESS && output.result == 0 && output.keyInfo.size > 0 && output.keyInfo.size <= 32) {
        if (infoOut) *infoOut = output.keyInfo;
        return 1;
    }
    return 0;
}

static int read_key_bytes(io_connect_t conn, const char key[4], uint32_t size, uint8_t *bufOut) {
    SMCRequest input = {0}, output = {0};
    input.key = fourcc(key);
    input.keyInfo.size = size;
    input.command = 5; /* read key bytes */
    kern_return_t res = call_smc(conn, &input, &output);
    if (res == KERN_SUCCESS && output.result == 0) {
        memcpy(bufOut, output.bytes, size);
        return 1;
    }
    return 0;
}

static int write_and_verify_key_bytes(io_connect_t conn, const char key[4], const uint8_t *bytes, uint32_t expectedSize) {
    SMCKeyInfo info = {0};
    if (!read_key_info(conn, key, &info) || info.size != expectedSize) {
        return 0;
    }
    SMCRequest input = {0}, output = {0};
    input.key = fourcc(key);
    input.keyInfo.size = expectedSize;
    input.command = 6; /* write key bytes */
    memcpy(input.bytes, bytes, expectedSize);
    kern_return_t res = call_smc(conn, &input, &output);
    if (res != KERN_SUCCESS || output.result != 0) {
        return 0;
    }
    uint8_t readBack[32] = {0};
    if (!read_key_bytes(conn, key, expectedSize, readBack)) {
        return 0;
    }
    return memcmp(bytes, readBack, expectedSize) == 0 ? 1 : 0;
}

int32_t BatteryLoggerReadCPUTemperature(double *temperature) {
    if (!temperature) return 0;
    io_connect_t connection = IO_OBJECT_NULL;
    if (!open_smc(&connection)) return 0;

    SMCKeyInfo info = {0};
    int ok = 0;
    if (read_key_info(connection, "TC0P", &info) && info.size >= 2) {
        uint8_t bytes[32] = {0};
        if (read_key_bytes(connection, "TC0P", info.size, bytes)) {
            if (info.type == fourcc("sp78")) {
                int16_t fixed = (int16_t)(((uint16_t)bytes[0] << 8) | bytes[1]);
                *temperature = (double)fixed / 256.0;
                ok = (*temperature >= 0.0 && *temperature <= 120.0) ? 1 : 0;
            } else if (info.type == fourcc("flt ") && info.size >= 4) {
                float decoded;
                memcpy(&decoded, bytes, sizeof(decoded));
                *temperature = decoded;
                ok = (*temperature >= 0.0 && *temperature <= 120.0) ? 1 : 0;
            }
        }
    }
    IOServiceClose(connection);
    return ok;
}

int32_t BatteryLoggerReadChargeLimit(int32_t *limit) {
    if (!limit) return 0;
    io_connect_t connection = IO_OBJECT_NULL;
    if (!open_smc(&connection)) return 0;

    SMCKeyInfo info = {0};
    int ok = 0;
    if (read_key_info(connection, "BCLM", &info) && info.size == 1) {
        uint8_t val = 0;
        if (read_key_bytes(connection, "BCLM", 1, &val)) {
            *limit = (int32_t)val;
            ok = 1;
        }
    }
    IOServiceClose(connection);
    return ok;
}

int32_t BatteryLoggerWriteChargeLimit(int32_t limit) {
    if (limit < 50 || limit > 100) return -2;
    io_connect_t connection = IO_OBJECT_NULL;
    if (!open_smc(&connection)) return -1;

    uint8_t val = (uint8_t)limit;
    int ok = write_and_verify_key_bytes(connection, "BCLM", &val, 1);
    IOServiceClose(connection);
    return ok ? 1 : -3;
}

int32_t BatteryLoggerSetChargingInhibited(int32_t inhibit) {
    io_connect_t connection = IO_OBJECT_NULL;
    if (!open_smc(&connection)) return -1;

    SMCKeyInfo info = {0};
    int ok = 0;
    if (read_key_info(connection, "CHTE", &info) && info.size == 4) {
        uint8_t bytes[4] = { inhibit ? 1 : 0, 0, 0, 0 };
        ok = write_and_verify_key_bytes(connection, "CHTE", bytes, 4);
    } else if (read_key_info(connection, "CH0B", &info) && info.size == 1) {
        uint8_t val = inhibit ? 0x02 : 0x00;
        int ok1 = write_and_verify_key_bytes(connection, "CH0B", &val, 1);
        int ok2 = 1;
        if (read_key_info(connection, "CH0C", &info) && info.size == 1) {
            ok2 = write_and_verify_key_bytes(connection, "CH0C", &val, 1);
        }
        ok = (ok1 && ok2) ? 1 : 0;
    }
    IOServiceClose(connection);
    return ok ? 1 : -3;
}

int32_t BatteryLoggerSetAdapterDisabled(int32_t disabled) {
    io_connect_t connection = IO_OBJECT_NULL;
    if (!open_smc(&connection)) return -1;

    SMCKeyInfo info = {0};
    int ok = 0;
    if (read_key_info(connection, "CHIE", &info) && info.size == 1) {
        uint8_t val = disabled ? 0x08 : 0x00;
        ok = write_and_verify_key_bytes(connection, "CHIE", &val, 1);
    } else if (read_key_info(connection, "CH0I", &info) && info.size == 1) {
        uint8_t val = disabled ? 0x01 : 0x00;
        ok = write_and_verify_key_bytes(connection, "CH0I", &val, 1);
    }
    IOServiceClose(connection);
    return ok ? 1 : -3;
}
