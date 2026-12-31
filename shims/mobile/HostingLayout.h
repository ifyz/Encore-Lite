#pragma once
#import <UIKit/UIKit.h>

// Main thread only. A disappearing page may be replaced before its last callback.
__attribute__((visibility("hidden"))) void encoreSetTranscript(UIScrollView *view, BOOL active);
__attribute__((visibility("hidden"))) UIScrollView *encoreActiveTranscript(void);
