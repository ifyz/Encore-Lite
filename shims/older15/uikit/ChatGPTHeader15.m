// A transparent header in Dot sits above the transcript. Keep its controls live,
// pass background touches through and follow the bottom only while the reader is there.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "../../mobile/ChatGPT1571.h"
#include <math.h>

static BOOL named(id object, const char *fragment) {
    return object && strstr(object_getClassName(object), fragment) != NULL;
}

// A clipped continuous corner can fold the horizontal sides out by (width - height)
// at both ends. Check the actual painted extent, not the Bezier control bounds.
static void fitCapsule(CAShapeLayer *layer, UIView *anchor) {
    CGRect r = [layer convertRect:anchor.bounds fromLayer:anchor.layer];
    CGFloat h = r.size.height, w = r.size.width;
    if (!layer.path || !layer.fillColor || layer.strokeColor || layer.hidden || h < 24 || w < h + 2 || !isfinite(w) ||
        !isfinite(h))
        return;
    CGRect box = CGPathGetPathBoundingBox(layer.path);
    if (fabs(box.size.width - w) > 1 || fabs(CGRectGetMidX(box) - CGRectGetMidX(r)) > 1 ||
        fabs(CGRectGetMidY(box) - CGRectGetMidY(r)) > 1 || fabs(box.size.height - (2 * w - h)) > 2)
        return;
    CGPathRef capsule = CGPathCreateWithRoundedRect(r, h / 2, h / 2, NULL);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.path = capsule;
    [CATransaction commit];
    CGPathRelease(capsule);
}

static void fitAnchor(UIView *anchor) {
    if (anchor.bounds.size.height > 90) return;
    for (CALayer *child in anchor.layer.sublayers) {
        if ([child isKindOfClass:CAShapeLayer.class]) fitCapsule((CAShapeLayer *)child, anchor);
    }
}

static void fitMessage(UIView *view) {
    if (view.bounds.size.height > 90) return;
    for (UIView *row in view.subviews) {
        for (UIView *anchor in row.subviews) {
            if (!named(anchor, "CalpicoMessageContextMenuAnchor")) continue;
            fitAnchor(anchor);
        }
    }
}

static void installBubbleLayout(void) {
    static BOOL installed;
    if (installed) return;
    Class message = objc_getClass("_TtCV19ChatGPTCalpicoRooms31CalpicoMessageContextMenuAnchor10AnchorView");
    if (!message || ![message isSubclassOfClass:UIView.class]) return;
    SEL layout = @selector(layoutSubviews);
    Method method = class_getInstanceMethod(message, layout);
    if (!method) return;
    void (*previous)(UIView *, SEL) = (void *)method_getImplementation(method);
    IMP change = imp_implementationWithBlock(^(UIView *view) {
        previous(view, layout);
        if (named(view.superview.superview, "CalpicoSimpleMessageContentView")) fitAnchor(view);
    });
    class_replaceMethod(message, layout, change, method_getTypeEncoding(method));
    installed = YES;
}

static BOOL iconView(UIView *v) {
    return named(v, "SwiftUI._UIGraphicsView") && !v.hidden && v.alpha >= 0.01 && v.userInteractionEnabled &&
           !v.subviews.count && !CGRectIsEmpty(v.bounds) && v.bounds.size.width <= 44 && v.bounds.size.height <= 44;
}

static UIView *directIcon(UIView *hit, UIView *page, CGPoint point) {
    UIView *icon = hit;
    if (named(hit, "_UIShapeHitTestingView")) {
        icon = nil;
        for (UIView *sibling in hit.superview.subviews) {
            if (!iconView(sibling)) continue;
            CGRect frame = [sibling convertRect:sibling.bounds toView:page];
            if (fabs(CGRectGetMidX(frame) - point.x) > 24 || fabs(CGRectGetMidY(frame) - point.y) > 24) continue;
            if (icon) return nil;
            icon = sibling;
        }
    }
    if (!iconView(icon)) return nil;
    UIView *v = icon.superview;
    while (v != page && named(v, "_UIInheritedView") && v.userInteractionEnabled && !v.gestureRecognizers.count)
        v = v.superview;
    return v == page ? icon : nil;
}

static NSObject *buttonForIcon(UIView *page, UIView *icon, CGPoint start, CGPoint end) {
    id<UICoordinateSpace> screen = page.window.screen.coordinateSpace;
    CGRect art = [icon convertRect:icon.bounds toCoordinateSpace:screen];
    start = [page convertPoint:start toCoordinateSpace:screen];
    end = [page convertPoint:end toCoordinateSpace:screen];
    // Activate only the one enabled SwiftUI button whose frame encloses both
    // ends of this tap and the icon itself. Leave ambiguous hits to UIKit.
    NSObject *match = nil;
    NSArray *groups = page.accessibilityElements;
    if (groups.count > 96) return nil;
    for (NSObject *group in groups) {
        if (!named(group, "SwiftUI.AccessibilityNode")) continue;
        NSArray *parts = group.isAccessibilityElement ? @[ group ] : group.accessibilityElements;
        if (parts.count > 64) return nil;
        for (NSObject *node in parts) {
            if (!named(node, "SwiftUI.AccessibilityNode") || !(node.accessibilityTraits & UIAccessibilityTraitButton))
                continue;
            CGRect frame = node.accessibilityFrame;
            if (!CGRectContainsPoint(frame, start) || !CGRectContainsPoint(frame, end)) continue;
            if (frame.size.width > 64 || frame.size.height > 64 ||
                !CGRectContainsRect(CGRectInset(frame, -1, -1), art) ||
                fabs(CGRectGetMidX(frame) - CGRectGetMidX(art)) > 2 ||
                fabs(CGRectGetMidY(frame) - CGRectGetMidY(art)) > 2 ||
                (node.accessibilityTraits & UIAccessibilityTraitNotEnabled) || (match && match != node))
                return nil;
            match = node;
        }
    }
    return match;
}

static BOOL blankInRow(UIView *hit) {
    if ([hit isKindOfClass:UICollectionView.class] && named(hit, "CalpicoMessagesCollectionView")) return YES;
    if (named(hit, "_UIHostingView") &&
        (named(hit.superview, "CalpicoTimestampDividerRow") || named(hit.superview, "CalpicoVerticalSpacingRow")))
        return YES;
    return hit.class == UIView.class && !hit.gestureRecognizers.count && !hit.isAccessibilityElement &&
           named(hit.superview, "CalpicoSimpleMessageContentView");
}

// Measure the gap in a common coordinate space. Ignore intermediate keyboard
// frames, partial-width panels and pages that already reserve enough room.
static CGFloat missingBottom(CGRect viewport, CGRect composer, CGFloat bottom) {
    CGFloat height = composer.size.height;
    CGFloat extra = CGRectGetMaxY(viewport) - bottom - CGRectGetMinY(composer) + 8;
    if (CGRectIsEmpty(viewport) || height < 32 || height > viewport.size.height / 2 ||
        fabs(composer.size.width - viewport.size.width) > 1 ||
        fabs(CGRectGetMidX(viewport) - CGRectGetMidX(composer)) > 1 ||
        CGRectGetMinY(composer) < CGRectGetMinY(viewport) || CGRectGetMaxY(composer) > CGRectGetMaxY(viewport) + 1 ||
        bottom < height || extra < 0.5 || extra > height + 1 || !isfinite(extra))
        return 0;
    return extra;
}

static void repairVisibleBubbles(UICollectionView *list) {
    for (UICollectionViewCell *cell in list.visibleCells) {
        for (UIView *view in cell.subviews) {
            if (named(view, "CalpicoSimpleMessageContentView")) fitMessage(view);
        }
    }
}

static BOOL opaqueBar(UINavigationBarAppearance *look) {
    return !look || look.backgroundImage || look.backgroundEffect || look.shadowImage ||
           (look.backgroundColor && CGColorGetAlpha(look.backgroundColor.CGColor) > 0.01) ||
           (look.shadowColor && CGColorGetAlpha(look.shadowColor.CGColor) > 0.01);
}

__attribute__((visibility("hidden")))
@interface EncoreHeaderSupport : NSObject<UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIViewController *owner;
@property (nonatomic, weak) UIView *wrapper;
@property (nonatomic, weak) UITextView *editor;
@property (nonatomic, weak) UIView *target;
@property (nonatomic, weak) UIView *icon;
@property (nonatomic, weak) UITouch *touch;
@property (nonatomic, weak) UINavigationItem *item;
@property (nonatomic, weak) UICollectionView *list;
@property (nonatomic, weak) UIView *composer;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, strong) CALayer *background;
@property (nonatomic) CGPoint start;
@property (nonatomic) NSTimeInterval began;
@property (nonatomic) BOOL scheduled;
@property (nonatomic) BOOL applying;
@property (nonatomic, copy) dispatch_block_t restoreBar;
@property (nonatomic) unsigned binding;
@property (nonatomic) BOOL positioned;
@property (nonatomic) BOOL following;
@property (nonatomic) BOOL tailPending;
@property (nonatomic) CGFloat uncorrectedBottom;
@property (nonatomic) CGFloat extraBottom;
- (void)refresh;
- (void)fitTranscript;
- (void)scheduleTail;
@end

// Only the transcript registered by the header has an overlaid composer.
static NSMapTable<UICollectionView *, EncoreHeaderSupport *> *transcripts;
static char headerKey, appearanceKey;

static BOOL movingList(UIScrollView *list) {
    return list.tracking || list.dragging || list.decelerating;
}

static CGFloat tailDistance(UIScrollView *list) {
    return list.contentSize.height + list.adjustedContentInset.bottom - CGRectGetMaxY(list.bounds);
}

static void installTranscriptLayout(void) {
    if (transcripts) return;
    Class cls = objc_getClass("ChatGPTCalpicoRooms.CalpicoMessagesCollectionView");
    if (!cls || ![cls isSubclassOfClass:UICollectionView.class]) return;
    SEL insetSelector = @selector(setContentInset:);
    SEL sizeSelector = @selector(setContentSize:);
    Method insetMethod = class_getInstanceMethod(cls, insetSelector);
    Method sizeMethod = class_getInstanceMethod(cls, sizeSelector);
    if (!insetMethod || !sizeMethod) return;
    transcripts = [NSMapTable weakToWeakObjectsMapTable];
    void (*setInset)(UICollectionView *, SEL, UIEdgeInsets) = (void *)method_getImplementation(insetMethod);
    void (*setSize)(UICollectionView *, SEL, CGSize) = (void *)method_getImplementation(sizeMethod);
    // The controller reapplies its own inset during each layout. Reconcile that
    // proposal once, without starting another layout from an inset observer.
    IMP insets = imp_implementationWithBlock(^(UICollectionView *list, UIEdgeInsets proposed) {
        EncoreHeaderSupport *support = [transcripts objectForKey:list];
        if (support.extraBottom > 0 && fabs(proposed.bottom - support.uncorrectedBottom) < 0.5 && list.window &&
            list.window == support.composer.window) {
            proposed.bottom += support.extraBottom;
            if (UIEdgeInsetsEqualToEdgeInsets(proposed, list.contentInset)) return;
        }
        setInset(list, insetSelector, proposed);
    });
    class_replaceMethod(cls, insetSelector, insets, method_getTypeEncoding(insetMethod));
    IMP sizes = imp_implementationWithBlock(^(UICollectionView *list, CGSize proposed) {
        EncoreHeaderSupport *support = [transcripts objectForKey:list];
        CGFloat old = list.contentSize.height;
        BOOL changed = support && old > 0 && proposed.height > 0 && fabs(proposed.height - old) >= 0.5;
        if (changed && !movingList(list) && fabs(tailDistance(list)) < 2) support.following = YES;
        setSize(list, sizeSelector, proposed);
        if (changed && fabs(list.contentSize.height - old) >= 0.5) {
            if (support.following && !movingList(list)) [support scheduleTail];
        }
    });
    class_replaceMethod(cls, sizeSelector, sizes, method_getTypeEncoding(sizeMethod));
}

static void installHeaderHitTest(Class host);

@implementation EncoreHeaderSupport
- (void)stopList {
    UICollectionView *list = _list;
    EncoreHeaderSupport *current = list ? [transcripts objectForKey:list] : nil;
    if (list && (!current || current == self)) {
        [transcripts removeObjectForKey:list];
        UIEdgeInsets inset = list.contentInset;
        if (_extraBottom && fabs(inset.bottom - _uncorrectedBottom - _extraBottom) < 0.5) {
            inset.bottom = _uncorrectedBottom;
            list.contentInset = inset;
        }
    }
    _binding++;
    _tailPending = NO;
    [_list.panGestureRecognizer removeTarget:self action:@selector(drag:)];
    _list = nil;
    _composer = nil;
    _positioned = NO;
    _following = NO;
    _extraBottom = 0;
}
- (void)drag:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        _positioned = YES;
        _following = NO;
    }
}
- (void)restoreAppearance {
    [_item removeObserver:self forKeyPath:@"standardAppearance" context:&appearanceKey];
    _item = nil;
    if (_restoreBar) _restoreBar();
    _restoreBar = nil;
    [_background removeFromSuperlayer];
}
- (void)detach {
    [self restoreAppearance];
    [self stopList];
    [_tap.view removeGestureRecognizer:_tap];
    _tap = nil;
    _editor = nil;
    _wrapper = nil;
    [NSNotificationCenter.defaultCenter removeObserver:self];
}
- (void)dealloc {
    [self detach];
}
- (void)bindList:(UIView *)page {
    if (_list && _composer && [_list isDescendantOfView:page] && [_composer isDescendantOfView:page]) return;
    UIView *composer = nil;
    UICollectionView *list = nil;
    for (UIView *host in page.subviews) {
        if (named(host, "CalpicoMessagesView")) {
            for (UIView *view in host.subviews.firstObject.subviews) {
                if ([view isKindOfClass:UICollectionView.class] && named(view, "CalpicoMessagesCollectionView"))
                    list = (UICollectionView *)view;
            }
        } else if (named(host, "_UIInheritedView") &&
                   named(host.subviews.firstObject, "CalpicoComposerHeightReporter")) {
            composer = host.subviews.firstObject;
        }
    }
    if (_list != list || _composer != composer) {
        [self stopList];
        _list = list;
        if (list) {
            [[transcripts objectForKey:list] stopList];
            [transcripts setObject:self forKey:list];
        }
        [list.panGestureRecognizer addTarget:self action:@selector(drag:)];
    }
    _composer = composer;
}
- (void)alignTail {
    UICollectionView *list = _list;
    if (!_following || !list.window.isKeyWindow || _wrapper.superview != _tap.view ||
        ![list isDescendantOfView:_tap.view] || movingList(list) || list.contentSize.height <= 0)
        return;
    CGFloat distance = tailDistance(list);
    CGFloat end = list.contentOffset.y + distance;
    if (!isfinite(end) || fabs(distance) <= 0.5 || end < -list.adjustedContentInset.top) return;
    [list setContentOffset:CGPointMake(list.contentOffset.x, end) animated:NO];
}
- (void)scheduleTail {
    if (_tailPending) return;
    _tailPending = YES;
    unsigned binding = _binding;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 70 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        typeof(self) support = weakSelf;
        if (support.binding != binding) return;
        support.tailPending = NO;
        [support alignTail];
    });
}
- (void)fitTranscript {
    UIView *page = _tap.view;
    if (!page.window || _wrapper.superview != page) return;
    [self bindList:page];
    UICollectionView *list = _list;
    UIView *composer = _composer;
    if (!list || !composer || composer.hidden || composer.superview.hidden || list.window != page.window ||
        composer.window != page.window || movingList(list) || list.contentSize.height <= 0)
        return;
    CGRect area = [list convertRect:list.bounds toView:page];
    CGRect panel = [composer convertRect:composer.bounds toView:page];
    CGFloat bottom = list.adjustedContentInset.bottom;
    CGFloat distance = tailDistance(list);
    if (fabs(distance) < 2 || (!_positioned && distance >= 0 && distance <= CGRectGetMaxY(area) - CGRectGetMinY(panel)))
        _following = YES;
    _positioned = YES;
    if (!_editor.isFirstResponder) {
        UIEdgeInsets inset = list.contentInset;
        CGFloat applied =
            _extraBottom && fabs(inset.bottom - _uncorrectedBottom - _extraBottom) < 0.5 ? _extraBottom : 0;
        CGFloat extra = round(missingBottom(area, panel, bottom - applied));
        _uncorrectedBottom = inset.bottom - applied;
        _extraBottom = extra;
        if (fabs(extra - applied) >= 0.5) {
            inset.bottom = _uncorrectedBottom + _extraBottom;
            list.contentInset = inset;
        }
    }
    [self alignTail];
}
- (void)edit:(NSNotification *)note {
    UITextView *field = note.object;
    if ([field isKindOfClass:UITextView.class] && field.isEditable && !field.isSecureTextEntry &&
        [field isDescendantOfView:_tap.view])
        _editor = field;
}
- (void)bindTo:(UIView *)page {
    if (!_tap) {
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(complete:)];
        _tap.cancelsTouchesInView = NO;
        _tap.delaysTouchesBegan = NO;
        _tap.delaysTouchesEnded = NO;
        _tap.allowedTouchTypes = @[ @(UITouchTypeDirect) ];
        _tap.delegate = self;
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(edit:)
                                                   name:UITextViewTextDidBeginEditingNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(keyboardChanged:)
                                                   name:UIKeyboardDidHideNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(keyboardChanged:)
                                                   name:UIKeyboardDidShowNotification
                                                 object:nil];
    }
    if (_tap.view != page) {
        [_tap.view removeGestureRecognizer:_tap];
        [page addGestureRecognizer:_tap];
    }
}
- (void)keyboardChanged:(NSNotification *)note {
    if (!_tap.view.window.isKeyWindow || _wrapper.superview != _tap.view) return;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 240 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        typeof(self) support = weakSelf;
        if (!support) return;
        [support fitTranscript];
        repairVisibleBubbles(support.list);
    });
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return !_icon || [other isKindOfClass:UIPanGestureRecognizer.class];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
    shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other {
    return _icon && other.view == recognizer.view && named(other, "SwiftUI.UIKitGestureRecognizer");
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    UIView *hit = touch.view, *page = recognizer.view;
    _icon = nil;
    if (!hit || !page.window.isKeyWindow || _wrapper.superview != page || _owner.viewIfLoaded.superview != _wrapper)
        return NO;
    CGPoint point = [touch locationInView:page];
    UIView *icon = directIcon(hit, page, point);
    if (!icon && !(_editor.isFirstResponder && blankInRow(hit))) return NO;
    _target = hit;
    _icon = icon;
    _start = point;
    _touch = touch;
    _began = touch.timestamp;
    return YES;
}
- (void)complete:(UITapGestureRecognizer *)tap {
    UIView *page = tap.view, *hit = _target;
    UIWindow *window = page.window;
    UITouch *touch = _touch;
    CGPoint point = [tap locationInView:page];
    if (tap.state != UIGestureRecognizerStateEnded || !window.isKeyWindow || _wrapper.superview != page ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive || !hit || !touch ||
        touch.view != hit || touch.timestamp - _began > 0.35 || hypot(point.x - _start.x, point.y - _start.y) > 9 ||
        ![hit isDescendantOfView:page] || [window hitTest:[page convertPoint:point toView:window] withEvent:nil] != hit)
        return;
    if (_icon && directIcon(hit, page, point) == _icon) {
        NSObject *button = buttonForIcon(page, _icon, _start, point);
        CGRect panel = [_composer convertRect:_composer.bounds toView:page];
        BOOL center = fabs(point.x - CGRectGetMidX(panel)) <= 22 && point.y < CGRectGetMinY(panel) &&
                      point.y > CGRectGetMinY(panel) - 100;
        BOOL active = [button accessibilityActivate];
        if (active && center) {
            _following = YES;
            [self scheduleTail];
        }
    } else if (_editor.isFirstResponder && !_editor.isSecureTextEntry && [_editor isDescendantOfView:page] &&
               blankInRow(hit) && point.y < CGRectGetMinY([_editor convertRect:_editor.bounds toView:page])) {
        [_editor resignFirstResponder];
    }
}
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    if (context != &appearanceKey) {
        [super observeValueForKeyPath:path ofObject:object change:change context:context];
        return;
    }
    if (_applying || object != _item || _scheduled || !opaqueBar(_item.standardAppearance)) return;
    _scheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf refresh];
    });
}
- (void)applyBar:(UINavigationItem *)item {
    if (_item != item) {
        [self restoreAppearance];
        _item = item;
        [item addObserver:self forKeyPath:@"standardAppearance" options:0 context:&appearanceKey];
    }
    if (opaqueBar(item.standardAppearance) || opaqueBar(item.scrollEdgeAppearance) ||
        opaqueBar(item.compactAppearance) || opaqueBar(item.compactScrollEdgeAppearance)) {
        // UIKit copies each appearance. Restore only the slots we still own.
        _applying = YES;
        if (_restoreBar) _restoreBar();
        UINavigationBarAppearance *standard = item.standardAppearance;
        UINavigationBarAppearance *edge = item.scrollEdgeAppearance;
        UINavigationBarAppearance *compact = item.compactAppearance;
        UINavigationBarAppearance *compactEdge = item.compactScrollEdgeAppearance;
        UINavigationBarAppearance *clear = [UINavigationBarAppearance new];
        [clear configureWithTransparentBackground];
        item.standardAppearance = clear;
        item.scrollEdgeAppearance = clear;
        item.compactAppearance = clear;
        item.compactScrollEdgeAppearance = clear;
        UINavigationBarAppearance *installed = item.standardAppearance;
        UINavigationBarAppearance *installedEdge = item.scrollEdgeAppearance;
        UINavigationBarAppearance *installedCompact = item.compactAppearance;
        UINavigationBarAppearance *installedCompactEdge = item.compactScrollEdgeAppearance;
        __weak UINavigationItem *weakItem = item;
        _restoreBar = ^{
            UINavigationItem *barItem = weakItem;
            if (barItem.standardAppearance == installed) barItem.standardAppearance = standard;
            if (barItem.scrollEdgeAppearance == installedEdge) barItem.scrollEdgeAppearance = edge;
            if (barItem.compactAppearance == installedCompact) barItem.compactAppearance = compact;
            if (barItem.compactScrollEdgeAppearance == installedCompactEdge)
                barItem.compactScrollEdgeAppearance = compactEdge;
        };
        _applying = NO;
    }
}
- (void)refresh {
    _scheduled = NO;
    UIView *wrap = _owner.viewIfLoaded.superview;
    if (!named(wrap, "ChatGPTCalpicoTibroHeaderHost") || !named(wrap.superview, "_UIHostingView")) {
        [self detach];
        return;
    }
    if (_wrapper && _wrapper != wrap) [self detach];
    _wrapper = wrap;
    installHeaderHitTest(object_getClass(wrap));
    [self bindTo:wrap.superview];
    [self bindList:wrap.superview];
    UIWindow *window = wrap.window;
    UINavigationController *nav = _owner.navigationController;
    UINavigationBar *bar = nav.navigationBar;
    UINavigationItem *item = bar.topItem;
    if (!window || !item || bar.hidden || bar.window != window || nav.topViewController.navigationItem != item ||
        ![wrap isDescendantOfView:nav.topViewController.viewIfLoaded]) {
        [self restoreAppearance];
        return;
    }
    [self applyBar:item];
    CGRect area = [bar convertRect:bar.bounds toView:wrap];
    CGFloat bottom = CGRectGetMaxY(area);
    for (UIView *view in _owner.viewIfLoaded.subviews) {
        if (!named(view, "OrbitAvatarSource") || view.hidden) continue;
        CGRect avatar = [view convertRect:view.bounds toView:wrap];
        if (CGRectIntersectsRect(area, avatar) && avatar.size.height < area.size.height * 2)
            bottom = MAX(bottom, CGRectGetMaxY(avatar));
    }
    area.origin.y -= nav.view.safeAreaInsets.top;
    area.size.height = bottom - area.origin.y;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_background) {
        _background = [CALayer layer];
        _background.zPosition = -1;
    }
    if (_background.superlayer != wrap.layer) [wrap.layer insertSublayer:_background atIndex:0];
    _background.frame = area;
    _background.backgroundColor =
        [UIColor.systemBackgroundColor resolvedColorWithTraitCollection:wrap.traitCollection].CGColor;
    [CATransaction commit];
}
@end

static void installHeaderHitTest(Class host) {
    if (!host || !strstr(class_getName(host), "SwiftUI16PlatformViewHost") ||
        !strstr(class_getName(host), "ChatGPTCalpicoTibroHeaderHost"))
        return;
    static char installed;
    SEL command = @selector(hitTest:withEvent:);
    Method method = class_getInstanceMethod(host, command);
    if (!method || objc_getAssociatedObject(host, &installed)) return;
    UIView *(*original)(UIView *, SEL, CGPoint, UIEvent *) = (void *)method_getImplementation(method);
    IMP route = imp_implementationWithBlock(^UIView *(UIView *view, CGPoint point, UIEvent *event) {
        UIView *hit = original(view, command, point, event);
        if (hit.superview == view && strstr(object_getClassName(hit), "_UIHostingView") &&
            named(hit.nextResponder, "ChatGPTCalpicoTibroHeaderHost17HostingController"))
            return nil;
        return hit;
    });
    class_replaceMethod(host, command, route, method_getTypeEncoding(method));
    objc_setAssociatedObject(host, &installed, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void prepareHeader(EncoreHeaderSupport *support) {
    if (!isChatGPT1571()) return;
    installBubbleLayout();
    installTranscriptLayout();
    [support refresh];
    repairVisibleBubbles(support.list);
    __weak EncoreHeaderSupport *weakSupport = support;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [weakSupport refresh];
        [weakSupport fitTranscript];
        repairVisibleBubbles(weakSupport.list);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1050 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [weakSupport fitTranscript];
        repairVisibleBubbles(weakSupport.list);
    });
}

__attribute__((visibility("hidden"))) void encoreRouteHeaderTouches(void *rawController) {
    UIViewController *controller = (__bridge UIViewController *)rawController;
    if (!controller || objc_getAssociatedObject(controller, &headerKey)) return;
    EncoreHeaderSupport *support = [EncoreHeaderSupport new];
    support.owner = controller;
    objc_setAssociatedObject(controller, &headerKey, support, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(controller, &headerKey) != support) return;
        installHeaderHitTest(object_getClass(controller.viewIfLoaded.superview));
        prepareHeader(support);
    });
}

__attribute__((visibility("hidden"))) void encoreDismantleHeader(UIViewController *controller) {
    EncoreHeaderSupport *support = objc_getAssociatedObject(controller, &headerKey);
    support.owner = nil;
    [support detach];
    objc_setAssociatedObject(controller, &headerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
