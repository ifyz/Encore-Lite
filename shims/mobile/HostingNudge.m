// Make an invalidated SwiftUI graph actually update.
//
// An Observation change invalidates the attribute that read the value
// (Graph.c), but on iOS 16 nothing schedules the update cycle that re-runs
// the body: it happens only when some other change or layout pass comes along. An app that
// finishes loading and flips an @Observable flag then stays on its previous
// screen until the next unrelated event.
//
// iOS 16's hosting view evaluates the invalidated graph in layoutSubviews, so
// ask every hosting view for a layout pass. Calls are coalesced to one per run
// loop turn, repeated a few times because the first update can be swallowed.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <string.h>
#include "ChatGPT1571.h"
#include "HostingPasses.h"

// A window can become visible before its scene is listed in connectedScenes.
// Track these weakly so a detached host never keeps its controller alive.
static NSHashTable<UIWindow *> *visibleWindows;
__attribute__((constructor)) static void observeWindows(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:nil usingBlock:^(NSNotification *note) {
            if (![NSThread isMainThread] || ![note.object isKindOfClass:UIWindow.class]) return;
            if (!visibleWindows) visibleWindows = NSHashTable.weakObjectsHashTable;
            [visibleWindows addObject:note.object];
        }];
}

static void markHostingViews(UIView *view, int depth) {
    if (depth > 64) return;
    const char *name = object_getClassName(view);
    if (strstr(name, "HostingView")) {
        [view setNeedsLayout];
    }
    for (UIView *child in view.subviews) markHostingViews(child, depth + 1);
}

static void nudgeAll(void) {
    NSMutableSet<UIWindow *> *windows = [NSMutableSet set];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class])
            [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
    }
    if (visibleWindows) [windows addObjectsFromArray:visibleWindows.allObjects];
    for (UIWindow *window in windows) {
        if (!window.isHidden) markHostingViews(window, 0);
    }
}

__attribute__((visibility("hidden"))) bool encoreUsesTrackedRefresh(void) {
    static dispatch_once_t once;
    static bool tracked;
    dispatch_once(&once, ^{
        tracked = isChatGPT1571();
    });
    return tracked;
}

void encoreNudgeHostingViews(void) {
    scheduleHostingPasses(encoreUsesTrackedRefresh(), nudgeAll);
}
