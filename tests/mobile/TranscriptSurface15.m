// Link this test with shims/mobile/HostingLayout.m. No app or scene is required.
#import "../../shims/older15/uikit/ChatGPTTranscript15.m"
#include <assert.h>
#include <stdio.h>

@interface TestTranscript : UICollectionView
@property(nonatomic, weak) UIWindow *testWindow;
@end
@implementation TestTranscript
- (UIWindow *)window { return _testWindow; }
@end

@interface TestBar : UINavigationBar
@property(nonatomic, weak) UIWindow *testWindow;
@end
@implementation TestBar
- (UIWindow *)window { return _testWindow; }
@end

static TestTranscript *makeList(Class cls) {
    return [[cls alloc] initWithFrame:CGRectMake(0, 91, 428, 835)
                 collectionViewLayout:[UICollectionViewFlowLayout new]];
}

int main(void) {
    @autoreleasepool {
        CGRect bounds = CGRectMake(0, 0, 428, 926);
        UIView *container = [[UIView alloc] initWithFrame:bounds];
        UIView *page = [[UIView alloc] initWithFrame:bounds];
        TestBar *bar = [[TestBar alloc] initWithFrame:CGRectMake(0, 47, 428, 44)];
        [container addSubview:page];
        [container addSubview:bar];
        TestTranscript *other = makeList(TestTranscript.class);
        other.testWindow = (UIWindow *)container;
        moved(other);
        assert(!objc_getAssociatedObject(other, &transcriptKey));
        other.testWindow = nil;

        Class cls = objc_allocateClassPair(TestTranscript.class, transcriptClass, 0);
        assert(cls);
        objc_registerClassPair(cls);
        TestTranscript *list = makeList(cls);
        [page addSubview:list];
        list.clipsToBounds = NO;
        // Only window identity is needed. Supply the page and bar normally
        // resolved by the navigation controller after attachment.
        list.testWindow = bar.testWindow = (UIWindow *)container;
        moved(list);
        EncoreTranscriptSurface *state = objc_getAssociatedObject(list, &transcriptKey);
        assert(state && !state.ready);
        state.page = page;
        state.bar = bar;
        state.ready = YES;
        encoreSetTranscript(list, YES);
        [state layout];
        assert(list.clipsToBounds && state.cover.superlayer == page.layer);
        assert(CGRectEqualToRect(state.cover.frame, CGRectMake(0, 0, 428, 91)));
        bar.hidden = YES;
        [state layout];
        assert(!state.cover.superlayer);
        bar.hidden = NO;
        bar.frame = CGRectMake(0, 20, 428, 44);
        [state layout];
        assert(CGRectGetHeight(state.cover.frame) == 64);
        list.testWindow = bar.testWindow = nil;
        moved(list);
        assert(!list.clipsToBounds && !state.cover.superlayer && !encoreActiveTranscript());
        assert(!objc_getAssociatedObject(list, &transcriptKey));
        puts("Transcript surface passed class isolation, bar resizing and detach");
    }
    return 0;
}
