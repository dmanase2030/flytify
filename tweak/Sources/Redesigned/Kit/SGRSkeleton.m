// Loading skeletons and empty states (SGRSkeleton.h). One overlay view per page, owned by an
// associated state on the page; a short poll while it stands is the only timer, and it stops
// the moment content lands or the page leaves its window. Nothing here walks a subtree, forces
// layout, or touches the list's insets -- the overlay is a sibling over the list's frame.
#import "Core/SGCore.h"
#import "SGRKit.h"
#import "SGRSkeleton.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

BOOL SGRSkeletonOn(void) {
    return SGEnabled(SGRKeyLoadingSkeleton);
}

// How long an empty list gets before the skeleton shows (a fast load never flashes it), how
// long the skeleton stands before it admits the page is empty, and the poll while it stands.
static const NSTimeInterval kGrace = 0.35;
static const NSTimeInterval kEmptyAfter = 3.0;
static const NSTimeInterval kHardCap = 5.0;
// A skeleton is for a page's first load only: if the list was not empty within
// this long of first being watched, whatever empties it later (a filter, a
// search, a keyboard) is not a load and never gets one.
static const NSTimeInterval kFirstLoadWindow = 2.5;
static const NSTimeInterval kPoll = 0.3;

static char kStateKey;

@interface SGRSkeletonState : NSObject
@property (nonatomic, weak) UIView *page;
@property (nonatomic, weak) UIScrollView *list;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, strong) UIView *overlay;
@property (nonatomic) NSTimeInterval emptySince;   // when the list was first seen empty, 0 = has content
@property (nonatomic) NSTimeInterval lastCheck;
@property (nonatomic) BOOL polling;
@property (nonatomic) BOOL emptyShown;
@property (nonatomic) NSTimeInterval firstWatch;
@property (nonatomic) NSTimeInterval suppressUntil;
@property (nonatomic) BOOL sawContent;    // this list has shown content: never skeleton it again
@property (nonatomic) BOOL interacted;    // the user touched/scrolled it: not a first load any more
@property (nonatomic) CGFloat firstOffsetY;
@property (nonatomic) BOOL offsetSeen;
@end
@implementation SGRSkeletonState
@end

#pragma mark - the placeholder shapes

static UIView *block(CGRect frame, CGFloat radius) {
    UIView *view = [[UIView alloc] initWithFrame:frame];
    view.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.userInteractionEnabled = NO;
    return view;
}

// The shapes for a kind, laid out in the overlay's bounds: the screen the user is waiting for,
// at the sizes the real one draws (Library's two-column cards, Search's two-column tiles,
// Home's shelf cards, a list's rows).
static void buildShapes(UIView *overlay, NSString *kind) {
    for (UIView *sub in [overlay.subviews copy]) [sub removeFromSuperview];
    CGFloat width = overlay.bounds.size.width;
    CGFloat height = overlay.bounds.size.height;
    if (!isfinite(width) || !isfinite(height) || width < 100 || height < 100) return;
    CGFloat margin = SGRSideMargin;
    CGFloat inner = width - margin * 2;

    if ([kind isEqualToString:@"library"]) {
        CGFloat gap = 12;
        CGFloat card = floor((inner - gap) / 2);
        for (NSInteger row = 0; row < 3; row++) {
            for (NSInteger col = 0; col < 2; col++) {
                CGFloat x = margin + col * (card + gap);
                CGFloat y = row * (card + 70);
                if (y > height) break;
                [overlay addSubview:block(CGRectMake(x, y, card, card), SGRRadiusArtworkValue())];
                [overlay addSubview:block(CGRectMake(x + 2, y + card + 10, card * 0.72, 13), 6)];
                [overlay addSubview:block(CGRectMake(x + 2, y + card + 29, card * 0.45, 11), 5)];
            }
        }
    } else if ([kind isEqualToString:@"search"]) {
        [overlay addSubview:block(CGRectMake(margin, 0, inner * 0.5, 15), 7)];
        CGFloat gap = 12;
        CGFloat tileW = floor((inner - gap) / 2);
        CGFloat tileH = 96;
        for (NSInteger row = 0; row < 4; row++) {
            for (NSInteger col = 0; col < 2; col++) {
                CGFloat x = margin + col * (tileW + gap);
                CGFloat y = 32 + row * (tileH + gap);
                if (y > height) break;
                [overlay addSubview:block(CGRectMake(x, y, tileW, tileH), SGRRadiusCardValue())];
                [overlay addSubview:block(CGRectMake(x + 12, y + 12, tileW * 0.55, 13), 6)];
            }
        }
    } else if ([kind isEqualToString:@"home"]) {
        CGFloat y = 0;
        for (NSInteger shelf = 0; shelf < 3 && y < height; shelf++) {
            [overlay addSubview:block(CGRectMake(margin, y, inner * 0.45, 17), 8)];
            y += 30;
            CGFloat card = floor((inner - 24) / 2.6);
            for (NSInteger col = 0; col < 3; col++) {
                CGFloat x = margin + col * (card + 12);
                [overlay addSubview:block(CGRectMake(x, y, card, card), SGRRadiusArtworkValue())];
                [overlay addSubview:block(CGRectMake(x + 2, y + card + 9, card * 0.7, 12), 6)];
            }
            y += card + 52;
        }
    } else {
        for (NSInteger row = 0; row < 8; row++) {
            CGFloat y = row * 76;
            if (y > height) break;
            [overlay addSubview:block(CGRectMake(margin, y, 56, 56), SGRRadiusThumbValue())];
            [overlay addSubview:block(CGRectMake(margin + 70, y + 8, inner * 0.55, 14), 7)];
            [overlay addSubview:block(CGRectMake(margin + 70, y + 31, inner * 0.35, 12), 6)];
        }
    }

    // The shimmer: one pale band sweeping the shapes, still under Reduce Motion.
    if (!SGRReduceMotion()) {
        CAGradientLayer *shimmer = [CAGradientLayer layer];
        shimmer.colors = @[(id)[UIColor colorWithWhite:1 alpha:0].CGColor,
                           (id)[UIColor colorWithWhite:1 alpha:0.10].CGColor,
                           (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
        shimmer.startPoint = CGPointMake(0, 0.5);
        shimmer.endPoint = CGPointMake(1, 0.5);
        shimmer.frame = CGRectMake(-width * 0.6, 0, width * 0.6, height);
        [overlay.layer addSublayer:shimmer];
        CABasicAnimation *sweep = [CABasicAnimation animationWithKeyPath:@"position.x"];
        sweep.fromValue = @(-width * 0.3);
        sweep.toValue = @(width * 1.3);
        sweep.duration = 1.4;
        sweep.repeatCount = HUGE_VALF;
        sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [shimmer addAnimation:sweep forKey:@"sweep"];
    }
}

static void buildEmpty(UIView *overlay, NSString *kind) {
    for (UIView *sub in [overlay.subviews copy]) [sub removeFromSuperview];
    for (CALayer *sub in [overlay.layer.sublayers copy]) [sub removeFromSuperlayer];
    CGFloat width = overlay.bounds.size.width;
    CGFloat height = overlay.bounds.size.height;

    NSString *symbol = @"music.note";
    NSString *title = @"Nothing here yet";
    NSString *line = @"When there is something to show, it will live here.";
    if ([kind isEqualToString:@"library"]) {
        symbol = @"books.vertical";
        line = @"Songs and albums you save will live here.";
    } else if ([kind isEqualToString:@"search"]) {
        symbol = @"magnifyingglass";
        line = @"Search for a song, artist or playlist to get started.";
    } else if ([kind isEqualToString:@"home"]) {
        symbol = @"house";
        line = @"Your music will show up here once it loads.";
    }

    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightLight];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                                                                    withConfiguration:config]];
    icon.tintColor = SGRSecondary();
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = CGRectMake(0, height * 0.28, width, 52);
    [overlay addSubview:icon];

    UILabel *titleLabel = [UILabel new];
    titleLabel.text = title;
    titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    titleLabel.textColor = SGRPrimary();
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.frame = CGRectMake(SGRSideMargin, height * 0.28 + 64, width - SGRSideMargin * 2, 26);
    [overlay addSubview:titleLabel];

    UILabel *lineLabel = [UILabel new];
    lineLabel.text = line;
    lineLabel.font = [UIFont systemFontOfSize:14];
    lineLabel.textColor = SGRSecondary();
    lineLabel.textAlignment = NSTextAlignmentCenter;
    lineLabel.numberOfLines = 2;
    lineLabel.frame = CGRectMake(SGRSideMargin * 2, height * 0.28 + 94, width - SGRSideMargin * 4, 40);
    [overlay addSubview:lineLabel];
}

#pragma mark - watching a page

// Content means the data source has items, not merely that a cell happens to
// be on screen: with the keyboard up, a big header inset, or the list scrolled
// past its first screen, visibleCells can read empty over a full library --
// which is how the skeleton used to stand over real content and then declare
// it "Nothing here yet". Counts are asked defensively; a list mid-reload whose
// counts throw is treated as having content rather than covered.
static BOOL listHasContent(UIScrollView *list) {
    if (!list) return YES;
    @try {
        if ([list isKindOfClass:UICollectionView.class]) {
            UICollectionView *collection = (UICollectionView *)list;
            if (collection.visibleCells.count > 0) return YES;
            for (NSInteger section = 0; section < collection.numberOfSections; section++)
                if ([collection numberOfItemsInSection:section] > 0) return YES;
            return NO;
        }
        if ([list isKindOfClass:UITableView.class]) {
            UITableView *table = (UITableView *)list;
            if (table.visibleCells.count > 0) return YES;
            for (NSInteger section = 0; section < table.numberOfSections; section++)
                if ([table numberOfRowsInSection:section] > 0) return YES;
            return NO;
        }
    } @catch (NSException *exception) {
        return YES;
    }
    return list.contentSize.height > list.bounds.size.height * 0.6;
}

static void removeOverlay(SGRSkeletonState *state, BOOL animated) {
    UIView *overlay = state.overlay;
    state.overlay = nil;
    state.emptyShown = NO;
    if (!overlay) return;
    if (animated && !SGRReduceMotion()) {
        [UIView animateWithDuration:0.25 animations:^{ overlay.alpha = 0; }
                         completion:^(BOOL done) { [overlay removeFromSuperview]; }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [overlay removeFromSuperview]; });
    } else {
        [overlay removeFromSuperview];
    }
}

static void check(SGRSkeletonState *state);

static void poll(SGRSkeletonState *state) {
    if (state.polling) return;
    state.polling = YES;
    __weak SGRSkeletonState *weakState = state;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPoll * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        SGRSkeletonState *strong = weakState;
        if (!strong) return;
        strong.polling = NO;
        check(strong);
    });
}

static void check(SGRSkeletonState *state) {
    UIView *page = state.page;
    UIScrollView *list = state.list;
    if (!page || !page.window || page.hidden || !list || !list.window || !SGRSkeletonOn()) {
        removeOverlay(state, NO);
        state.emptySince = 0;
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (listHasContent(list)) {
        // Latched: a list that has shown content once never gets a skeleton
        // again, however it is emptied later (filter, search, keyboard).
        state.sawContent = YES;
        state.emptySince = 0;
        removeOverlay(state, YES);
        return;
    }
    if (state.sawContent || state.interacted) {
        removeOverlay(state, NO);
        return;
    }
    // A touch or a scroll means the user is already in the page; whatever is
    // happening now is not the first load the skeleton stands in for.
    if (!state.offsetSeen) {
        state.offsetSeen = YES;
        state.firstOffsetY = list.contentOffset.y;
    }
    if (list.isDragging || list.isTracking || list.isDecelerating ||
        fabs(list.contentOffset.y - state.firstOffsetY) > 24) {
        state.interacted = YES;
        removeOverlay(state, NO);
        return;
    }
    if (now < state.suppressUntil) return;
    // Only a list empty from its first moments gets a skeleton: one emptied
    // later by a filter or a search is an empty result, not a load, and
    // Spotify's own words stand there.
    if (state.firstWatch && now - state.firstWatch > kFirstLoadWindow && !state.overlay) return;
    if (state.emptySince == 0) state.emptySince = now;
    NSTimeInterval emptyFor = now - state.emptySince;
    if (emptyFor > kHardCap) {
        // Hard cap: never shimmer or cover a page forever (offline, error, genuine empty).
        removeOverlay(state, YES);
        state.emptySince = 0;
        state.suppressUntil = now + 60;
        state.interacted = YES;   // and never re-arm on this page
        return;
    }
    if (emptyFor < kGrace) {
        poll(state);
        return;
    }

    // The overlay stands over the list's frame in the page, below the list's
    // top inset (the header and chips live in that band) and inserted just
    // above the list's own ancestor in the page, so the page's header -- a
    // later sibling -- stays over it instead of under a black sheet. It takes
    // no touches.
    CGRect frame = (list && [list isDescendantOfView:page])
        ? [list convertRect:list.bounds toView:page] : page.bounds;
    if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y) ||
        !isfinite(frame.size.width) || !isfinite(frame.size.height)) return;
    CGFloat topInset = isfinite(list.adjustedContentInset.top)
        ? MIN(MAX(list.adjustedContentInset.top, 0), frame.size.height * 0.6) : 0;
    frame.origin.y += topInset + 8;
    frame.size.height = MAX(0, frame.size.height - topInset - 8);
    if (!state.overlay) {
        state.overlay = [UIView new];
        state.overlay.userInteractionEnabled = NO;
        state.overlay.accessibilityElementsHidden = YES;
        state.overlay.accessibilityIdentifier = @"flytify.skeletonOverlay";
        state.overlay.backgroundColor = UIColor.blackColor;
        state.overlay.alpha = 0;
        UIView *ancestor = list;
        while (ancestor && ancestor.superview && ancestor.superview != page)
            ancestor = ancestor.superview;
        if (ancestor && ancestor.superview == page)
            [page insertSubview:state.overlay aboveSubview:ancestor];
        else
            [page addSubview:state.overlay];
        state.overlay.frame = frame;
        buildShapes(state.overlay, state.kind);
        [UIView animateWithDuration:SGRReduceMotion() ? 0 : 0.2
                         animations:^{ state.overlay.alpha = 1; }];
    } else if (!CGRectEqualToRect(state.overlay.frame, frame)) {
        state.overlay.frame = frame;
        if (!state.emptyShown) buildShapes(state.overlay, state.kind);
    }
    if (emptyFor >= kEmptyAfter && !state.emptyShown) {
        // The empty words only where there is truly nothing: no items by
        // count (checked above) and no scrollable content either.
        if (list.contentSize.height > list.bounds.size.height + 1) {
            state.sawContent = YES;
            removeOverlay(state, YES);
            return;
        }
        state.emptyShown = YES;
        buildEmpty(state.overlay, state.kind);
    }
    poll(state);
}

void SGRSkeletonWatch(UIView *page, UIScrollView *list, NSString *kind) {
    if (!page) return;
    // Main lists only, ever: the drawer, Settings and Mod pages have their own
    // rows from the first frame, and a skeleton standing over them (the blank
    // bars over Your plan) is wrong even when it does not crash. The kind
    // whitelist is the contract; the class check is the belt to its braces.
    BOOL known = [kind isEqualToString:@"home"] || [kind isEqualToString:@"library"] ||
                 [kind isEqualToString:@"search"];
    if (!known) {
        SGRSkeletonState *stale = objc_getAssociatedObject(page, &kStateKey);
        if (stale) removeOverlay(stale, NO);
        return;
    }
    for (UIResponder *r = page; r; r = r.nextResponder) {
        NSString *name = NSStringFromClass(r.class);
        if ([name containsString:@"SideDrawer"] || [name containsString:@"SettingsList"] ||
            [name containsString:@"SGMod"] || [name containsString:@"SGPage"]) {
            SGRSkeletonState *stale = objc_getAssociatedObject(page, &kStateKey);
            if (stale) removeOverlay(stale, NO);
            return;
        }
        if ([r isKindOfClass:UIViewController.class]) break;
    }
    SGRSkeletonState *state = objc_getAssociatedObject(page, &kStateKey);
    if (!SGRSkeletonOn() || !list) {
        if (state) {
            removeOverlay(state, NO);
            state.emptySince = 0;
            state.list = nil;
        }
        return;
    }
    if (!state) {
        state = [SGRSkeletonState new];
        state.page = page;
        objc_setAssociatedObject(page, &kStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (state.list != list) {
        state.list = list;
        state.emptySince = 0;
        state.offsetSeen = NO;
        // The latches carry over a list swap on the same page: a search or
        // filter that hands the page a fresh empty list is not a first load.
        if (!state.sawContent && !state.interacted) {
            state.firstWatch = [NSDate timeIntervalSinceReferenceDate];
            state.suppressUntil = 0;
        }
        removeOverlay(state, NO);
    }
    if (!state.firstWatch) state.firstWatch = [NSDate timeIntervalSinceReferenceDate];
    state.kind = kind ?: @"list";
    // Layout passes come thick while scrolling; the clock keeps this to a glance.
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - state.lastCheck < 0.2 && !state.overlay) return;
    state.lastCheck = now;
    check(state);
}
