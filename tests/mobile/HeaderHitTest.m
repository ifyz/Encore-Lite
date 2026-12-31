// Link with shims/older15/uikit/ChatGPTHeader15.m.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>

extern void encoreRouteHeaderTouches(void *controller);
extern void encoreDismantleHeader(UIViewController *controller);

@interface SampleSwiftUI16PlatformViewHost_ChatGPTCalpicoTibroHeaderHost : UIView
@end
@implementation SampleSwiftUI16PlatformViewHost_ChatGPTCalpicoTibroHeaderHost
@end
@interface Sample_UIHostingView : UIView
@end
@implementation Sample_UIHostingView
@end
@interface SampleChatGPTCalpicoTibroHeaderHost17HostingController : UIViewController
@end
@implementation SampleChatGPTCalpicoTibroHeaderHost17HostingController
@end

static void attach(UIViewController *controller, UIView *host) {
    controller.view = [[Sample_UIHostingView alloc] initWithFrame:host.bounds];
    [host addSubview:controller.view];
    encoreRouteHeaderTouches((__bridge void *)controller);
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

int main(void) {
    @autoreleasepool {
        CGRect frame = CGRectMake(0, 0, 320, 480);
        UIView *root = [[UIView alloc] initWithFrame:frame];
        UIView *messages = [[UIView alloc] initWithFrame:frame];
        UIView *host = [[SampleSwiftUI16PlatformViewHost_ChatGPTCalpicoTibroHeaderHost alloc] initWithFrame:frame];
        [root addSubview:messages];
        [root addSubview:host];
        UIViewController *header = [SampleChatGPTCalpicoTibroHeaderHost17HostingController new];
        attach(header, host);
        UIView *button = [[UIView alloc] initWithFrame:CGRectMake(100, 12, 120, 44)];
        [header.view addSubview:button];
        CGPoint content = CGPointMake(160, 300);
        assert([root hitTest:content withEvent:nil] == messages);
        assert([root hitTest:button.center withEvent:nil] == button);

        SEL selector = @selector(hitTest:withEvent:);
        IMP installed = class_getMethodImplementation(host.class, selector);
        encoreRouteHeaderTouches((__bridge void *)header);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        assert(installed == class_getMethodImplementation(host.class, selector));

        UIViewController *unrelated = [UIViewController new];
        [header.view removeFromSuperview];
        attach(unrelated, host);
        assert([root hitTest:content withEvent:nil] == unrelated.view);
        encoreDismantleHeader(unrelated);
        encoreDismantleHeader(header);
        [host removeFromSuperview];
        attach(header, root);
        assert([root hitTest:content withEvent:nil] == header.view);
        encoreDismantleHeader(header);
        puts("Header hit testing passed transparency, child controls, repeated attachment and isolation");
    }
    return 0;
}
