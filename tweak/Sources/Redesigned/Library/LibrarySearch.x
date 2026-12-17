// Library redesign: the search inside the library, the page the header's magnifier opens.
//
// Tree (trees/clean/library/04.txt:21-63): YourLibrarySearchView holds the same YourLibraryContentView and list
// as the library itself, and over them YourLibrarySearchHeaderView 402x142 -- LiquidGlass.GradientView (the
// scrim) and, at {0, 94}, a SearchHeaderLibraryLayout of two shapes 32pt tall: the field,
// id=Components.Header.UI.Toolbar.SearchField 320x32 r=4, and id=Components.Header.UI.Toolbar.ButtonContainer
// 58x32 r=4 around Cancel. Both already draw Reprise_LiquidGlassKit's LiquidGlass.SearchBarView inside
// themselves, so there is nothing to put behind them: what Spotify's own glass is missing here is the shape.
// They become capsules, which is the shape the Search tab's field has (Redesigned/Navbar/SearchField.x), and
// the scrim goes the way it goes on every other redesigned page.
//
// The header is 142pt and holds no filter chips, so there is nothing here to close up: LibraryHeader.x shrinks
// a header only where chips leave a band behind.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Library.h"

static char kFieldKey, kCancelKey, kBackdropKey, kChromeAlphaKey, kChromeHiddenKey, kFieldWiredKey;

static UIView *childNamed(UIView *host, NSString *marker) {
    for (UIView *sub in host.subviews) {
        if ([NSStringFromClass(sub.class) containsString:marker]) return sub;
    }
    return nil;
}

static void capsule(UIView *shape) {
    CGFloat height = shape.bounds.size.height;
    if (height < 24) return;
    CALayer *layer = shape.layer;
    if (layer.cornerRadius != height / 2) layer.cornerRadius = height / 2;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    if (!layer.masksToBounds) layer.masksToBounds = YES;
}


// The search page sits over the library. Its containers are clear (Spotify's,
// and the background changer's clearing), so the library header and grid
// showed through under this page's own field -- two headers, two bars. An
// opaque backdrop at the back ends that, below a chosen background view where
// one is installed. The background changer leaves it alone by identifier
// (Kit/SGRBackground.m), the Search tab's backdrop arrangement.
static void installBackdrop(UIView *page) {
    if (!page) return;
    if (![page.backgroundColor isEqual:UIColor.blackColor]) page.backgroundColor = UIColor.blackColor;
    if (!page.opaque) page.opaque = YES;
    UIView *backdrop = objc_getAssociatedObject(page, &kBackdropKey);
    if (!backdrop) {
        backdrop = [UIView new];
        backdrop.backgroundColor = UIColor.blackColor;
        backdrop.opaque = YES;
        backdrop.userInteractionEnabled = NO;
        backdrop.accessibilityElementsHidden = YES;
        backdrop.accessibilityIdentifier = @"flytify.librarySearchBackdrop";
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(page, &kBackdropKey, backdrop, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(backdrop.frame, page.bounds)) backdrop.frame = page.bounds;
    if (backdrop.superview == page) return;
    UIView *background = nil;
    for (UIView *sub in page.subviews)
        if ([NSStringFromClass(sub.class) containsString:@"SGRBackgroundView"]) background = sub;
    if (background) [page insertSubview:backdrop belowSubview:background];
    else [page insertSubview:backdrop atIndex:0];
}

// While typing, the keyboard covers the tab bar and now playing card and
// clips what is left. Both stand down and come back exactly as they were on
// resign/Cancel or when the page goes; only views this hid are restored.
static void setChromeHidden(UIView *view, BOOL hidden, NSInteger depth) {
    if (!view || depth > 6) return;
    NSString *name = NSStringFromClass(view.class);
    if ([name containsString:@"TabBarView"] || [name containsString:@"NowPlayingBarContainer"]
        || [name containsString:@"NowPlayingBarView"]) {
        if (hidden) {
            if (!objc_getAssociatedObject(view, &kChromeHiddenKey)) {
                objc_setAssociatedObject(view, &kChromeAlphaKey, @(view.alpha),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(view, &kChromeHiddenKey, @YES,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                view.alpha = 0;
                view.userInteractionEnabled = NO;
            }
        } else if (objc_getAssociatedObject(view, &kChromeHiddenKey)) {
            NSNumber *alpha = objc_getAssociatedObject(view, &kChromeAlphaKey);
            objc_setAssociatedObject(view, &kChromeHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &kChromeAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (view.alpha == 0) view.alpha = alpha ? alpha.doubleValue : 1;
            view.userInteractionEnabled = YES;
        }
        return;
    }
    for (UIView *sub in view.subviews.copy) setChromeHidden(sub, hidden, depth + 1);
}

static void chromeForKeyboard(UIView *page, BOOL hidden) {
    if (page.window) setChromeHidden(page.window, hidden, 0);
}

// The typing field inside the header's field shape, wired once so the chrome
// follows the keyboard even where no layout pass runs on resign.
static UITextField *fieldIn(UIView *header) {
    __block UITextField *found = nil;
    SGForEachView(header, ^(UIView *view) {
        if (!found && [view isKindOfClass:UITextField.class]) found = (UITextField *)view;
    });
    return found;
}

@interface SGRLibrarySearchFieldWatch : NSObject
@property (nonatomic, weak) UIView *page;
- (void)began:(UITextField *)field;
- (void)ended:(UITextField *)field;
@end
@implementation SGRLibrarySearchFieldWatch
- (void)began:(UITextField *)field { chromeForKeyboard(self.page, YES); }
- (void)ended:(UITextField *)field { chromeForKeyboard(self.page, NO); }
@end

static void wireField(UIView *page, UIView *header) {
    UITextField *field = fieldIn(header);
    if (!field) return;
    if (!objc_getAssociatedObject(field, &kFieldWiredKey)) {
        SGRLibrarySearchFieldWatch *watch = [SGRLibrarySearchFieldWatch new];
        watch.page = page;
        [field addTarget:watch action:@selector(began:) forControlEvents:UIControlEventEditingDidBegin];
        [field addTarget:watch action:@selector(ended:) forControlEvents:UIControlEventEditingDidEnd];
        objc_setAssociatedObject(field, &kFieldWiredKey, watch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    chromeForKeyboard(page, field.isFirstResponder);
}

%hook _TtC28YourLibrary_YourLibraryXImpl21YourLibrarySearchView
- (void)willMoveToWindow:(UIWindow *)newWindow {
    // Restore while the old window is still reachable; after the move it is not.
    if (!newWindow) chromeForKeyboard((UIView *)self, NO);
    %orig;
}
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) installBackdrop((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    installBackdrop((UIView *)self);
    UIView *header = childNamed((UIView *)self, @"YourLibrarySearchHeaderView");
    if (!header) return;
    wireField((UIView *)self, header);
    // The search's list takes the layout the Library's toggle picked, like a folder's does.
    SGRLibraryLayoutPage((UIView *)self, header, NO);
    SGRLibraryClearScrim(header);
    UIView *field = SGRFindByIdentifier(header, @"Components.Header.UI.Toolbar.SearchField", &kFieldKey);
    UIView *cancel = SGRFindByIdentifier(header, @"Components.Header.UI.Toolbar.ButtonContainer", &kCancelKey);
    capsule(field);
    capsule(cancel);

    // The first pass the field had a size on: before that there is no shape to report.
    static BOOL logged;
    if (!logged && field.bounds.size.height > 1) {
        logged = YES;
        SGLog(@"redesign library: search field %@ at r=%.1f, cancel %@", NSStringFromCGRect(field.bounds),
              field.layer.cornerRadius, cancel ? @"a capsule too" : @"not found");
    }
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC28YourLibrary_YourLibraryXImpl21YourLibrarySearchView"]);
}
