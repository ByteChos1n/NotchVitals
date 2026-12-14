#include <IOKit/IOKitLib.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include <time.h>
typedef struct {
 uint32_t key;
 char version[6];
 uint32_t limits[4];
 struct {uint32_t size,type; uint8_t flags;} info;
 uint8_t result,status,op;
 uint32_t index;
 uint8_t bytes[32];
} Packet;
static io_connect_t port;
static const uint64_t second = 1000000000ULL;
static int query(Packet *in, Packet *out) {
    if (!port) {
        // A failed connection should not trigger a new lookup for every core.
        static uint64_t retryConnection;
        uint64_t now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
        if (now < retryConnection) return 0;
        retryConnection = now + 2 * second;
        io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
        if (!svc) return 0;
        kern_return_t r = IOServiceOpen(svc, mach_task_self(), 0, &port);
        IOObjectRelease(svc);
        if (r) { port = 0; return 0; }
    }
    size_t n = sizeof(Packet);
    if (IOConnectCallStructMethod(port, 2, in, sizeof(Packet), out, &n)) {
        IOServiceClose(port);
        port = 0;
        return 0;
    }
    return n == sizeof(Packet) && !out->result;
}
// M5 Max: 18 CPU cores followed by two fan tachometers and battery temperature.
double sensor(unsigned index){
 static const uint32_t keys[] = {
   'Tp00','Tp04','Tp08','Tp0C','Tp0G','Tp0K','Tp0O','Tp0R','Tp0U',
   'Tp0X','Tp0a','Tp0d','Tp0g','Tp0j','Tp0m','Tp0p','Tp0u','Tp0y','F0Ac','F1Ac','TB0T'
 };
 enum { count=sizeof(keys)/sizeof(*keys) };
 static Packet requests[count];
 static uint64_t retryKey[count];
 if(index>=count)return NAN;
 Packet *i=&requests[index],o={0};
 if(!i->info.size){
   if(retryKey[index] && clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)<retryKey[index])return NAN;
   i->key=keys[index];
   i->op=9;
   int ok=query(i,&o);
   // A missing or unsupported key is common on other Macs. Retry it lazily,
   // without slowing down working sensors or caching a connection failure.
   uint32_t size=o.info.size, type=o.info.type;
   int supported=(type=='flt ' && size==4) || ((type=='fpe2' || type=='sp78') && size==2);
   if(!ok || !supported){
     if(port)retryKey[index]=clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)+60*second;
     return NAN;
   }
   retryKey[index]=0;
   i->info=o.info;
   i->op=5;
 }
 if(!query(i,&o)){i->info.size=0;return NAN;}
 if(i->info.type=='flt '){float f;memcpy(&f,o.bytes,4);return f;}
 if(i->info.type=='fpe2')return (o.bytes[0]*256+o.bytes[1])/4.;
 if(i->info.type=='sp78')return (int8_t)o.bytes[0]+o.bytes[1]/256.;
 return NAN;
}

#include <mach/mach.h>
typedef struct { host_cpu_load_info_data_t ticks; int ready; } CPUHistory;
static double measureCPU(CPUHistory *previous, int reset) {
    if (reset) previous->ready = 0;
    host_cpu_load_info_data_t now;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    static host_t host;
    if (!host) host = mach_host_self();
    if (host_statistics(host, HOST_CPU_LOAD_INFO,
                        (host_info_t)&now, &count) != KERN_SUCCESS) {
        previous->ready = 0;
        return NAN;
    }
    uint64_t total = 0, idle = 0;
    for (int k = 0; k < CPU_STATE_MAX; k++) {
        uint32_t delta = now.cpu_ticks[k] - previous->ticks.cpu_ticks[k];
        total += delta;
        if (k == CPU_STATE_IDLE) idle = delta;
    }
    previous->ticks = now;
    if (!previous->ready) { previous->ready = 1; return NAN; }
    return total ? 100.0 * (total - idle) / total : NAN;
}

// Both run on the main thread. A diagnostic must not reset the menu bar sampler.
double cpuUsage(int reset) {
    static CPUHistory menu;
    return measureCPU(&menu,reset);
}

double diagnosticCPU(int reset) {
    static CPUHistory scan;
    return measureCPU(&scan,reset);
}

#include <sys/sysctl.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <stdlib.h>

double memoryUsed(void) {
    vm_statistics64_data_t vm;
    mach_msg_type_number_t n = HOST_VM_INFO64_COUNT;
    host_t host = mach_host_self();
    kern_return_t result = host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &n);
    mach_port_deallocate(mach_task_self(), host);
    if (result != KERN_SUCCESS) return NAN;
    // Exclude file caches and reclaimable pages.
    return ((double)vm.internal_page_count - vm.purgeable_count +
            vm.wire_count + vm.compressor_page_count) * vm_kernel_page_size;
}

double swapUsed(void) {
    struct xsw_usage swap;
    size_t size = sizeof(swap);
    return sysctlbyname("vm.swapusage", &swap, &size, NULL, 0) ? NAN : swap.xsu_used;
}

// Return a signature of the active interfaces so hot-plugging resets the baseline.
int networkTotals(double *received, double *sent) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    // Main-thread sampler. Grow once per interface-list size change.
    static char *buf;
    static size_t capacity;
    size_t size = capacity;
    if (!buf || sysctl(mib,6,buf,&size,NULL,0)) {
        if (sysctl(mib,6,NULL,&size,NULL,0) || !size) return 0;
        char *larger = realloc(buf,size+4096);
        if (!larger) return 0;
        buf = larger;
        capacity = size = size+4096;
        if (sysctl(mib,6,buf,&size,NULL,0)) return 0;
    }
    unsigned signature = 0;
    *received = *sent = 0;
    for (size_t offset=0; offset+4<=size;) {
        struct if_msghdr2 *msg = (void *)(buf+offset);
        if (msg->ifm_msglen < 4 || msg->ifm_msglen > size-offset) return 0;
        offset += msg->ifm_msglen;
        if (msg->ifm_type != RTM_IFINFO2 || msg->ifm_msglen < sizeof(*msg)+sizeof(struct sockaddr_dl)
            || !(msg->ifm_flags & IFF_UP)) continue;
        struct sockaddr_dl *addr = (void *)(msg+1);
        if (addr->sdl_family != AF_LINK || addr->sdl_nlen < 3 || memcmp(addr->sdl_data,"en",2)) continue;
        signature = signature*31 + msg->ifm_index;
        *received += msg->ifm_data.ifi_ibytes;
        *sent += msg->ifm_data.ifi_obytes;
    }
    return signature;
}

#include <libproc.h>
#include <mach/mach_time.h>
#include <unistd.h>

// Both counters use Mach ticks. One fully busy core corresponds to 100%.
double processUsage(int reset, double *memoryMB) {
    static uint64_t lastTime, lastCPU;
    struct rusage_info_v2 usage;
    *memoryMB = NAN;
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V2, (rusage_info_t *)&usage)) {
        lastTime = 0;
        return NAN;
    }
    uint64_t now = mach_absolute_time();
    uint64_t cpu = usage.ri_user_time + usage.ri_system_time;
    *memoryMB = usage.ri_phys_footprint / 1000000.0;
    double percent = NAN;
    if (!reset && lastTime && now > lastTime && cpu >= lastCPU)
        percent = 100.0 * (cpu-lastCPU) / (now-lastTime);
    lastTime = now;
    lastCPU = cpu;
    return percent;
}
