// Build this file by itself with UIKit and QuartzCore on iOS 15.
#import "../../shims/older15/uikit/ChatGPTHeader15.m"
#include <assert.h>
#include <stdio.h>

static void checkBottom(void) {
    CGRect list = CGRectMake(0, 0, 428, 926);
    CGRect panel = CGRectMake(0, 770, 428, 100);
    assert(missingBottom(list, panel, 100) == 64);
    assert(missingBottom(list, panel, 164) == 0);
    assert(missingBottom(list, CGRectOffset(panel, 0, -200), 100) == 0);
    assert(missingBottom(list, CGRectInset(panel, 30, 0), 100) == 0);
    assert(missingBottom(list, panel, NAN) == 0);

    UICollectionView *view = [[UICollectionView alloc] initWithFrame:list
                                             collectionViewLayout:[UICollectionViewFlowLayout new]];
    EncoreHeaderSupport *support = [EncoreHeaderSupport new];
    for (CGFloat bottom = 164; bottom <= 165; bottom++) {
        view.contentInset = UIEdgeInsetsMake(10, 0, bottom, 0);
        support.list = view;
        support.uncorrectedBottom = 100;
        support.extraBottom = 64;
        [support scheduleTail];
        [support stopList];
        assert(!support.list && !support.tailPending && !support.following);
        assert(view.contentInset.bottom == (bottom == 164 ? 100 : 165));
        assert(view.contentInset.top == 10);
    }
}

static void checkBubble(void) {
    UIView *anchor = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 120, 44)];
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.frame = anchor.bounds;
    [anchor.layer addSublayer:layer];
    layer.fillColor = UIColor.blueColor.CGColor;
    layer.path = [UIBezierPath bezierPathWithRect:CGRectMake(0, -76, 120, 196)].CGPath;
    fitCapsule(layer, anchor);
    assert(CGRectEqualToRect(CGPathGetPathBoundingBox(layer.path), anchor.bounds));
    UIBezierPath *ordinary = [UIBezierPath bezierPathWithRect:anchor.bounds];
    layer.path = ordinary.CGPath;
    fitCapsule(layer, anchor);
    assert(CGPathEqualToPath(layer.path, ordinary.CGPath));
}

static void checkAppearance(void) {
    EncoreHeaderSupport *support = [EncoreHeaderSupport new];
    UINavigationItem *item = [UINavigationItem new];
    UINavigationBarAppearance *base = [UINavigationBarAppearance new];
    [base configureWithOpaqueBackground];
    item.standardAppearance = base;
    [support applyBar:item];
    assert(!opaqueBar(item.standardAppearance));
    item.scrollEdgeAppearance = base;
    UINavigationBarAppearance *newer = item.scrollEdgeAppearance;
    [support detach];
    [support detach];
    assert(opaqueBar(item.standardAppearance) && item.scrollEdgeAppearance == newer);
    assert(!item.compactAppearance && !item.compactScrollEdgeAppearance);
}

int main(void) {
    @autoreleasepool {
        checkBottom();
        checkBubble();
        checkAppearance();
        puts("Transcript insets, bubble bounds and appearance restoration passed");
    }
    return 0;
}
