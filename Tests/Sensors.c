#include <IOKit/IOKitLib.h>
#include <assert.h>
#include <stdio.h>
#include <time.h>

// Use a synthetic clock and SMC. Never contact the machine's sensors in this test.
static uint64_t simulatedTime;
static int calls, missing = 1, malformed;
static kern_return_t respond(mach_port_t,uint32_t,const void *,size_t,void *,size_t *);
#define IOConnectCallStructMethod respond
#define clock_gettime_nsec_np(clock) (simulatedTime)
#include "../Sensors.c"

static kern_return_t respond(mach_port_t port,uint32_t selector,const void *in,size_t n,void *out,size_t *len) {
    const Packet *request = in;
    Packet *reply = out;
    calls++;
    assert(port && selector == 2 && n == sizeof(Packet) && *len == n);
    if (missing && request->key != 'F0Ac') reply->result = 1;
    else if (request->op == 9) {
        reply->info.type = 'flt ';
        reply->info.size = malformed ? 1 : 4;
    } else {
        assert(request->op == 5);
        float reading = 43;
        memcpy(reply->bytes,&reading,sizeof(reading));
    }
    return 0;
}

int main(void) {
    port = 1;
    for (int i = 0; i < 30; i++) {
        assert(isnan(sensor(0)) && sensor(18) == 43);
        simulatedTime += 2000000000ULL;
    }
    assert(calls == 32); // One failed probe, one valid lookup, 30 actual readings.
    missing = 0;
    assert(sensor(0) == 43 && calls == 34);
    malformed = 1;
    assert(isnan(sensor(19)) && isnan(sensor(19)) && calls == 35);
    assert(isnan(sensor(21)) && calls == 35);
    puts("Sensor retry, recovery and malformed reply checks passed");
}
