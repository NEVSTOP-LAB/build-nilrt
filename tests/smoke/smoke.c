#include <time.h>
#include <nilrt_probe.h>

int nilrt_c_tick(void)
{
    struct timespec now;
    return clock_gettime(CLOCK_MONOTONIC, &now) + NILRT_PROBE_RESULT;
}
