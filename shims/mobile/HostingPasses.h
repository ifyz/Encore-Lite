#pragma once
#include <dispatch/dispatch.h>
#include <stdbool.h>

static inline void scheduleHostingPasses(bool readerRetriesOnly, void (*nudge)(void)) {
    static const int delays[] = {0, 80, 160, 320, 640};
    static unsigned pending;
    unsigned count = readerRetriesOnly ? 1 : sizeof(delays) / sizeof(delays[0]);
    for (unsigned slot = 0; slot < count; ++slot) {
        unsigned bit = 1u << slot;
        if (pending & bit) continue;
        pending |= bit;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delays[slot] * NSEC_PER_MSEC),
                       dispatch_get_main_queue(), ^{
            pending &= ~bit;
            nudge();
        });
    }
}
