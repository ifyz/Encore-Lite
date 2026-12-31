#include "../../shims/mobile/ChatGPT1571.h"
#include "../../shims/mobile/HostingPasses.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned passes;
static void countPass(void) {
    ++passes;
}

static void burst(bool readerRetriesOnly) {
    for (unsigned change = 0; change < 1000; ++change)
        scheduleHostingPasses(readerRetriesOnly, countPass);
}

int main(void) {
    bool targeted = matchesChatGPT1571("com.openai.chat", "19H117");
    assert(targeted);
    assert(!matchesChatGPT1571("com.openai.chat.extension", "19H117"));
    assert(!matchesChatGPT1571("com.openai.chat", "19H117x"));
    assert(!matchesChatGPT1571(NULL, "19H117"));
    assert(!matchesChatGPT1571("com.openai.chat", NULL));
    dispatch_queue_t queue = dispatch_get_main_queue();
    dispatch_async(queue, ^{
        burst(targeted);
        assert(passes == 0);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), queue, ^{
            assert(passes == 1);
            burst(targeted);
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 900 * NSEC_PER_MSEC), queue, ^{
            assert(passes == 2);
            passes = 0;
            burst(false);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 900 * NSEC_PER_MSEC), queue, ^{
                assert(passes == 5);
                puts("Hosting passes: two bursts, two prompt passes; default schedule preserved");
                exit(0);
            });
        });
    });
    dispatch_main();
}
