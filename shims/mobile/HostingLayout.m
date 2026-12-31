// A SwiftUI root can feed layout requests back into the same Core Animation
// commit hundreds of times. Let UIKit make progress, then carry outstanding
// requests to the next frame. Allow extra passes for size changes, but an
// alternating pair of proposed sizes must not restart the budget indefinitely.
#import "HostingLayout.h"
#import <objc/runtime.h>

@interface EncoreHostPasses : NSObject {
@public
    NSUInteger passes, total;
    CGSize size;
    BOOL pending;
    Class wrapper;
    BOOL root;
@package
    BOOL inLayout, retry, replayed;
}
@end
@implementation EncoreHostPasses
@end

// Keep the existing four passes at each stable size. Allow two more
// full sets for remeasurement before yielding to the main queue.
enum { stableLimit = 4, frameLimit = 3 * stableLimit };
static char passesKey, classKey, sceneKey;

// Keep the narrower budget local to the window displaying the transcript.
// The collection view can go away before the next scheduled pass.
static __weak UIScrollView *activeTranscript;

void encoreSetTranscript(UIScrollView *view, BOOL active) {
    if (active) activeTranscript = view;
    else if (activeTranscript == view) activeTranscript = nil;
}

UIScrollView *encoreActiveTranscript(void) {
    return activeTranscript;
}

// A second full-window host can inherit the concrete root's methods.
// Exclude embedded controls and windows in unrelated scenes.
static BOOL fullHost(UIView *view) {
    UIWindow *window = view.window;
    if (!window || !CGSizeEqualToSize(view.bounds.size, window.bounds.size)) return NO;
    id scope = window.windowScene ?: (id)window;
    return objc_getAssociatedObject(scope, &sceneKey) != nil;
}

static void wrapHostMethod(Class cls, SEL selector, BOOL isLayout) {
    Method method = class_getInstanceMethod(cls, selector);
    void (*original)(UIView *, SEL) = (void *)method_getImplementation(method);
    IMP wrapped = imp_implementationWithBlock(^(UIView *view) {
        EncoreHostPasses *state = NSThread.isMainThread
            ? objc_getAssociatedObject(view, &passesKey) : nil;
        if (NSThread.isMainThread && (!state || !state->root) &&
            (state || isLayout) && !fullHost(view)) {
            original(view, selector);
            return;
        }
        if (!state && isLayout && NSThread.isMainThread) {
            state = [EncoreHostPasses new];
            state->wrapper = cls;
            objc_setAssociatedObject(view, &passesKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // A separately registered subclass can call its wrapped superclass.
        // Count the pass only at the first wrapper for this instance.
        BOOL outer = state && state->wrapper == cls;
        UIWindow *window = outer ? activeTranscript.window : nil;
        BOOL transcript = window && window == view.window;
        if (outer) {
            NSUInteger limit = transcript ? 1 : stableLimit;
            CGSize size = view.bounds.size;
            if (isLayout) {
                if (!state->total) {
                    __weak UIView *host = view;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 16 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                        BOOL pending = state->pending;
                        state->pending = NO;
                        state->total = 0;
                        state->passes = 0;
                        BOOL retry = state->retry && !pending;
                        state->retry = NO;
                        if (pending || retry) {
                            [host setNeedsLayout];
                            state->replayed = retry;
                        }
                    });
                }
                if (state->total >= frameLimit) {
                    state->pending = YES;
                    return;
                }
                if (!CGSizeEqualToSize(size, state->size)) {
                    state->replayed = NO;
                    state->size = size;
                    state->passes = 0;
                }
                if (state->passes >= limit) {
                    // A redundant direct layout may be a side effect of
                    // replaying the previous pass. Don't keep it alive.
                    if (transcript) {
                        if (!state->replayed) state->retry = YES;
                    } else {
                        state->pending = YES;
                    }
                    return;
                }
                state->passes++;
                state->total++;
            } else if (state->total >= frameLimit ||
                       (state->passes >= limit && CGSizeEqualToSize(size, state->size))) {
                // A layout can mark itself dirty indefinitely. Allow one
                // follow-up. External requests always get their own pass.
                if (transcript && state->inLayout && CGSizeEqualToSize(size, state->size)) {
                    if (!state->replayed) state->retry = YES;
                } else {
                    state->pending = YES;
                }
                return;
            } else {
                state->replayed = NO;
            }
        }
        if (!transcript || !isLayout) {
            original(view, selector);
            return;
        }
        BOOL previous = state->inLayout;
        state->inLayout = YES;
        @try {
            original(view, selector);
        } @finally {
            state->inLayout = previous;
        }
    });
    // Add inherited methods on this concrete class only. Replacing a
    // superclass implementation would affect unrelated UIKit views.
    if (!class_addMethod(cls, selector, wrapped, method_getTypeEncoding(method)))
        class_replaceMethod(cls, selector, wrapped, method_getTypeEncoding(method));
}

void encoreTrackHostingLayout(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    Class cls = object_getClass(view);
    if (![NSStringFromClass(cls) containsString:@"HostingView"]) return;
    id scope = view.window.windowScene ?: (id)view.window;
    if (scope) objc_setAssociatedObject(scope, &sceneKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    EncoreHostPasses *existing = objc_getAssociatedObject(view, &passesKey);
    if (existing) {
        existing->root = YES;
        return;
    }
    if (!objc_getAssociatedObject(cls, &classKey)) {
        wrapHostMethod(cls, @selector(layoutSubviews), YES);
        wrapHostMethod(cls, @selector(setNeedsLayout), NO);
        objc_setAssociatedObject(cls, &classKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    EncoreHostPasses *root = [EncoreHostPasses new];
    root->wrapper = cls;
    root->root = YES;
    objc_setAssociatedObject(view, &passesKey, root, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
