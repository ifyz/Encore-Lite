#pragma once
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

// In LINUX DO on iOS 15 the one-pixel divider in each SwiftUI list cell
// runs down the exact middle of its host. Preserve the divider at the row edge.
static BOOL centerRule15(CGRect frame, CGRect row, CGFloat scale) {
    if (scale <= 0 || CGRectIsEmpty(frame) || CGRectIsEmpty(row)) return NO;
    CGFloat pixel = 1 / scale;
    return fabs(frame.size.width - pixel) < pixel * 0.1 &&
           fabs(CGRectGetMidX(frame) - CGRectGetMidX(row)) <= pixel &&
           fabs(CGRectGetMinY(frame) - CGRectGetMinY(row)) <= pixel &&
           fabs(CGRectGetMaxY(frame) - CGRectGetMaxY(row)) <= pixel &&
           row.size.height >= 32 && row.size.width > 2 * pixel;
}

static BOOL separatorColor15(UIView *rule) {
    CGColorRef color = rule.layer.backgroundColor;
    if (!color) return NO;
    UIColor *separator = [UIColor.separatorColor resolvedColorWithTraitCollection:rule.traitCollection];
    if (CGColorEqualToColor(color, separator.CGColor)) return YES;
    // SwiftUI's conversion through floating-point colors may round a channel.
    CGFloat r, g, b, a, sr, sg, sb, sa;
    if (![[UIColor colorWithCGColor:color] getRed:&r green:&g blue:&b alpha:&a] ||
        ![separator getRed:&sr green:&sg blue:&sb alpha:&sa]) return NO;
    CGFloat tolerance = 1.0 / 255.0;
    return fabs(r - sr) <= tolerance && fabs(g - sg) <= tolerance &&
           fabs(b - sb) <= tolerance && fabs(a - sa) <= tolerance;
}

static void positionFeedRule15(UIView *rule) {
    CGRect frame = rule.frame;
    if (frame.size.width > 1 || frame.size.height < 32) return;
    UIView *host = rule.superview;
    CGRect row = host.bounds;
    if (!centerRule15(frame, row, rule.traitCollection.displayScale)) return;
    UIView *content = host.superview;
    UITableViewCell *cell = (UITableViewCell *)content.superview;
    if (![cell isKindOfClass:UITableViewCell.class] || cell.contentView != content ||
        strcmp(object_getClassName(cell), "SwiftUI.ListTableViewCell") != 0) return;
    if (fabs(content.bounds.size.width - row.size.width) > 1 || fabs(content.bounds.size.height - row.size.height) > 1) return;
    if (!separatorColor15(rule)) return;
    CGFloat pixel = frame.size.width;
    [UIView performWithoutAnimation:^{
        rule.frame = CGRectMake(CGRectGetMinX(row), CGRectGetMaxY(row) - pixel, row.size.width, pixel);
    }];
}

static void installFeedSeparators15(void) {
#if !TARGET_OS_MACCATALYST
    if (@available(iOS 16, *)) return;
#endif
    // In a two-column layout a vertical divider can be intentional.
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"org.linuxdo.community"]) return;
    Class graphics = NSClassFromString(@"SwiftUI._UIGraphicsView") ?: objc_lookUpClass("_TtC7SwiftUI15_UIGraphicsView");
    SEL layout = @selector(layoutSubviews);
    Method method = graphics ? class_getInstanceMethod(graphics, layout) : NULL;
    if (!method) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void (*original)(UIView *, SEL) = (void *)method_getImplementation(method);
        IMP replacement = imp_implementationWithBlock(^(UIView *view) {
            original(view, layout);
            if ([NSThread isMainThread]) positionFeedRule15(view);
        });
        // Override an inherited method on the graphics class only.
        if (!class_addMethod(graphics, layout, replacement, method_getTypeEncoding(method)))
            method_setImplementation(method, replacement);
    });
}
