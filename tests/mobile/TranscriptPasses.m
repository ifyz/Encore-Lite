// Link with shims/mobile/HostingLayout.m.
#import "../../shims/mobile/HostingLayout.h"
#include <stdio.h>

extern void encoreTrackHostingLayout(UIView *);

@interface SampleTranscript : UIScrollView
@property (nonatomic, weak) UIWindow *testWindow;
@end
@implementation SampleTranscript
- (UIWindow *)window {
    return _testWindow;
}
@end

@interface TestThreadHostingView : UIView
@property (nonatomic) unsigned requests, layouts;
@property (nonatomic, weak) UIWindow *testWindow;
@end
@implementation TestThreadHostingView
- (UIWindow *)window {
    return _testWindow;
}
- (void)setNeedsLayout {
    self.requests++;
}
- (void)layoutSubviews {
    self.layouts++;
    [self setNeedsLayout];
}
@end

static void drain(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}
int main(void) {
    @autoreleasepool {
        CGRect frame = CGRectMake(0, 0, 428, 926);
        TestThreadHostingView *host = [[TestThreadHostingView alloc] initWithFrame:frame];
        TestThreadHostingView *other = [[TestThreadHostingView alloc] initWithFrame:frame];
        encoreTrackHostingLayout(host);
        encoreTrackHostingLayout(other);
        SampleTranscript *list = [SampleTranscript new];
        host.testWindow = list.testWindow = (UIWindow *)host;
        encoreSetTranscript(list, YES);
        other.testWindow = (UIWindow *)other;
        host.requests = other.requests = host.layouts = other.layouts = 0;
        [host layoutSubviews];
        if (host.layouts != 1 || host.requests != 0) return 1;
        drain();
        if (host.requests != 1) return 2;
        [host layoutSubviews];
        drain();
        if (host.requests != 1 || host.layouts != 2) return 3;
        [host layoutSubviews];
        [host layoutSubviews];
        drain();
        if (host.requests != 1 || host.layouts != 3) return 9;
        [host setNeedsLayout];
        [host layoutSubviews];
        for (int i = 0; i < 100; i++) {
            [host setNeedsLayout];
            [host layoutSubviews];
            [other layoutSubviews];
        }
        if (host.layouts != 4 || host.requests != 2) return 4;
        if (other.layouts != 4 || other.requests != 3) return 5;
        drain();
        if (host.requests != 3 || other.requests != 4) return 6;
        unsigned start = host.layouts;
        for (int i = 0; i < 50; i++) {
            host.bounds = CGRectMake(0, 0, 428, 550 + (i & 1));
            [host layoutSubviews];
        }
        if (host.layouts - start != 12) return 7;
        drain();
        SampleTranscript *previous = [SampleTranscript new];
        encoreSetTranscript(previous, NO);
        if (encoreActiveTranscript() != list) return 10;
        encoreSetTranscript(list, NO);
        start = host.layouts;
        for (int i = 0; i < 30; i++)
            [host layoutSubviews];
        if (host.layouts - start != 4) return 8;
        puts("Thread layout passed isolation, bounded retry, external requests, resize and exit");
    }
    return 0;
}
