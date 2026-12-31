// On this transcript the collection can draw through a transparent navigation
// bar. Back just the overlap with the page's color. The real bar keeps the title.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "../../mobile/ChatGPT1571.h"
#import "../../mobile/HostingLayout.h"

static char transcriptKey, installedKey;
static const char *transcriptClass =
    "_TtGCC25ChatGPTMessagesCollection28ChatCollectionViewController14CollectionView"
    "O17CodexRemoteThread25CodexRemoteTranscriptItem__";

__attribute__((visibility("hidden")))
@interface EncoreTranscriptSurface : NSObject
@property(nonatomic, weak) UICollectionView *list;
@property(nonatomic, weak) UINavigationBar *bar;
@property(nonatomic, weak) UIView *page;
@property(nonatomic, strong) CALayer *cover;
@property(nonatomic) CGRect pageBounds;
@property(nonatomic) CGRect barFrame;
@property(nonatomic) CGFloat safeTop;
@property(nonatomic) UIUserInterfaceStyle style;
@property(nonatomic) BOOL wasClipped;
@property(nonatomic) BOOL ready;
@property(nonatomic) BOOL pending;
@property(nonatomic) unsigned attempts;
- (void)attach;
- (void)detach;
- (void)layout;
@end

@implementation EncoreTranscriptSurface
- (void)dealloc {
    [_cover removeFromSuperlayer];
}
- (void)detach {
    encoreSetTranscript(_list, NO);
    if (_ready && !_wasClipped) _list.clipsToBounds = NO;
    [_cover removeFromSuperlayer];
    _bar = nil;
    _page = nil;
    _ready = NO;
}
- (void)attach {
    // Navigation can finish presenting the page after the list joins its window.
    static const unsigned waits[] = {0, 75, 200, 420, 850};
    if (_ready || _pending || !_list.window || _attempts >= sizeof(waits) / sizeof(*waits)) return;
    _pending = YES;
    unsigned delay = waits[_attempts++];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        typeof(self) state = weakSelf;
        if (!state || objc_getAssociatedObject(state.list, &transcriptKey) != state) return;
        state.pending = NO;
        [state resolve];
    });
}
- (void)resolve {
    UICollectionView *list = _list;
    UIWindow *window = list.window;
    if (!window) return;
    UIResponder *responder = list;
    UINavigationController *nav = nil;
    for (unsigned i = 0; responder && i < 26; ++i, responder = responder.nextResponder) {
        if (![responder isKindOfClass:UIViewController.class]) continue;
        nav = ((UIViewController *)responder).navigationController;
        if (nav) break;
    }
    UIView *page = nav.topViewController.viewIfLoaded;
    UINavigationBar *bar = nav.navigationBar;
    if (!page || ![list isDescendantOfView:page] || bar.window != window || bar.hidden ||
        CGRectIsEmpty(bar.bounds) || CGRectIsEmpty(list.bounds)) {
        [self attach];
        return;
    }
    _bar = bar;
    _page = page;
    _wasClipped = list.clipsToBounds;
    _ready = YES;
    encoreSetTranscript(list, YES);
    [self layout];
}
- (void)layout {
    UICollectionView *list = _list;
    if (!_ready) return;
    UIView *page = _page;
    UINavigationBar *bar = _bar;
    if (!list.window || !page || !bar || bar.window != list.window || bar.hidden) {
        [_cover removeFromSuperlayer];
        return;
    }
    if (!list.clipsToBounds) list.clipsToBounds = YES;
    // Scrolling changes the list's bounds origin on every frame. Only changes
    // to the page or the bar require a new surface.
    UIUserInterfaceStyle style = list.traitCollection.userInterfaceStyle;
    if (_cover.superlayer == page.layer && CGRectEqualToRect(_pageBounds, page.bounds) &&
        CGRectEqualToRect(_barFrame, bar.frame) && _style == style && _safeTop == page.safeAreaInsets.top) return;

    CGFloat top = CGRectGetMinY(page.bounds);
    CGFloat bottom = CGRectGetMaxY([bar convertRect:bar.bounds toView:page]);
    if (bottom <= top || bottom - top > page.bounds.size.height / 2 ||
        ![list isDescendantOfView:page] || [bar isDescendantOfView:page]) {
        [_cover removeFromSuperlayer];
        return;
    }
    _pageBounds = page.bounds;
    _barFrame = bar.frame;
    _safeTop = page.safeAreaInsets.top;
    _style = style;
    UIColor *color = [list.backgroundColor resolvedColorWithTraitCollection:list.traitCollection];
    if (!color || CGColorGetAlpha(color.CGColor) < 0.99)
        color = [UIColor.systemBackgroundColor resolvedColorWithTraitCollection:list.traitCollection];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_cover) {
        _cover = [CALayer layer];
        _cover.zPosition = 1;
        _cover.opaque = YES;
    }
    _cover.backgroundColor = color.CGColor;
    _cover.frame = CGRectMake(CGRectGetMinX(page.bounds), top, CGRectGetWidth(page.bounds), bottom - top);
    if (_cover.superlayer != page.layer) [page.layer addSublayer:_cover];
    [CATransaction commit];
}
@end

static void watchLayout(Class cls) {
    if (objc_getAssociatedObject(cls, &installedKey)) return;
    SEL selector = @selector(layoutSubviews);
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return;
    void (*original)(UICollectionView *, SEL) = (void *)method_getImplementation(method);
    IMP arrange = imp_implementationWithBlock(^(UICollectionView *list) {
        original(list, selector);
        EncoreTranscriptSurface *state = objc_getAssociatedObject(list, &transcriptKey);
        [state layout];
    });
    class_replaceMethod(cls, selector, arrange, method_getTypeEncoding(method));
    objc_setAssociatedObject(cls, &installedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// The Swift generic subclass is created lazily. Recognize it on attachment
// without depending on either of UIKit's data-source invalidation selectors.
static void moved(UICollectionView *list) {
    Class cls = object_getClass(list);
    while (cls && !strncmp(class_getName(cls), "NSKVONotifying_", sizeof("NSKVONotifying_") - 1))
        cls = class_getSuperclass(cls);
    if (!cls || strcmp(class_getName(cls), transcriptClass)) return;
    EncoreTranscriptSurface *state = objc_getAssociatedObject(list, &transcriptKey);
    if (!list.window) {
        [state detach];
        objc_setAssociatedObject(list, &transcriptKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!state) {
        watchLayout(cls);
        state = [EncoreTranscriptSurface new];
        state.list = list;
        objc_setAssociatedObject(list, &transcriptKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [state attach];
}

__attribute__((constructor)) static void installTranscript(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!isChatGPT1571()) return;
        Class cls = objc_getClass("UICollectionView");
        SEL selector = @selector(didMoveToWindow);
        Method method = class_getInstanceMethod(cls, selector);
        if (!method) return;
        void (*original)(UICollectionView *, SEL) = (void *)method_getImplementation(method);
        IMP observe = imp_implementationWithBlock(^(UICollectionView *list) {
            original(list, selector);
            moved(list);
        });
        class_replaceMethod(cls, selector, observe, method_getTypeEncoding(method));
    });
}
