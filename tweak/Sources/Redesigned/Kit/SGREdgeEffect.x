// The redesign's copy of Native/Appearance/EdgeEffect.x.
// Soft top edge: iOS 27 resolves a scroll view's automatic top edge effect to the hard style, the
// flat dark band under the navigation bar (UIKit.ScrollEdgeEffectView in trees/continuous/1.txt).
// Setting the soft style brings back iOS 26's thin fading blur. Set on every layout pass as well as
// on arrival, in case UIKit resolves the style again after the page appears.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRAccent.h"

// The Top edge setting, read once at launch: 0 Blur, the soft style above; 1 Solid, the hard
// flat band; 2 Off, the effect hidden so content runs to the top.
static NSInteger topEdgeMode(void) {
    static NSInteger mode = -1;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mode = SGInt(SGRKeyTopEdge, 0);
        if (mode < 0 || mode > 2) mode = 0;
    });
    return mode;
}

static void soften(UIScrollView *scrollView) {
    if (@available(iOS 26.0, *)) {
        // The player list keeps no top edge either way (Player/PlayerScroll.x hides it: nothing
        // scrolls under its header, the blur only blurs it).
        if ([scrollView.accessibilityIdentifier isEqualToString:@"scrolling_npv_collection_view_accessibility_identifier"]) return;
        // The mode last applied here, so a layout pass the setters themselves cause does not
        // apply it again, and UIKit resolving the style anew is still caught.
        static char setKey;
        NSInteger mode = topEdgeMode();
        UIScrollEdgeEffect *top = scrollView.topEdgeEffect;
        NSNumber *applied = objc_getAssociatedObject(scrollView, &setKey);
        UIScrollEdgeEffectStyle *style = mode == 1 ? UIScrollEdgeEffectStyle.hardStyle
                                                   : UIScrollEdgeEffectStyle.softStyle;
        if (applied && applied.integerValue == mode && top.hidden == (mode == 2)
            && (mode == 2 || top.style == style)) return;
        top.hidden = mode == 2;
        if (mode != 2) top.style = style;
        objc_setAssociatedObject(scrollView, &setKey, @(mode), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"top edge %ld: first scroll view %@", (long)mode, NSStringFromClass(scrollView.class)); });
    }
}

%hook UIScrollView
- (void)didMoveToWindow {
    %orig;
    if (self.window) soften(self);
}

- (void)layoutSubviews {
    %orig;
    if (self.window) soften(self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
