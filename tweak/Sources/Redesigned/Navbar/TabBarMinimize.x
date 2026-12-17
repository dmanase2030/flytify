// What minimizes the glass bar and what brings it back (TabBar.x draws it): a page scrolled down by a
// finger or the fling after it, and scrolled back up or to its top (MinimizeStep.h). After the bar changes some
// other way (a tap on its circle, a tab, the player), only a new touch minimizes it again: the fling still
// running would otherwise undo the tap at once; another tab (TabBar.x);
// and the full screen player opening or closing, which takes Spotify's pictures of the bars to move with it
// and would have moved the card from the tab bar's row back up to its place above the bar.
//
// Only a page's own scroll views count: those inside Spotify's tab bar container. The player and the now
// playing bar are outside it, and a shelf scrolling sideways has nothing to scroll down.
#import "Core/SGCore.h"
#import "Navbar.h"
#import "MinimizeStep.h"
#import "Shared/Player/PlayerEvents.h"

static Class sg_containerClass;
static __weak UIScrollView *sg_page, *sg_other;
static SGRMinimizeTrack sg_track;
static BOOL sg_waitForTouch;
// Re-entrancy and coalescing (see scrolled and applyPending).
static BOOL sg_inScrolled, sg_applying, sg_pending, sg_wantMinimized, sg_scheduled;
// Until then the scroll only follows the offset (see applyPending).
static CFTimeInterval sg_settleUntil;
static BOOL sg_settlingTo, sg_settleLanded;
// The bar's spring (SGRMotionBar, 0.26 s) and a little after it.
static const CFTimeInterval kSGRSettleTime = 0.4;

static BOOL inContainer(UIView *view) {
    for (UIResponder *r = view.nextResponder; r; r = r.nextResponder) if ([r isKindOfClass:sg_containerClass]) return YES;
    return NO;
}

// The one pending change from the scroll, made on the main queue's next turn.
static void applyPending(void) {
    sg_scheduled = NO;
    if (!sg_pending) return;
    sg_pending = NO;
    BOOL minimized = sg_wantMinimized;
    // Decided again since (the scroll turned back, or the bar changed some other way).
    if (minimized != sg_track.minimized) return;
    if (minimized == SGRTabBarMinimized() || (minimized && !SGEnabled(SGRKeyNavbarMinimize))) return;
    if (minimized && sg_waitForTouch) return;
    // While the bar is rebuilt, a layout pass it causes can move the page's contentOffset and call
    // setContentOffset again; that is not a scroll of the user's and is not read as one.
    sg_applying = YES;
    @try {
        SGRSetTabBarMinimized(minimized, YES);
    } @finally {
        sg_applying = NO;
    }
    // Rebuilding the bar lays the page out again, and its offset can jump (insets, safe area). For the
    // length of the bar's move the scroll follows the offset instead of measuring travel from before
    // the jump, which read as a scroll the other way and turned the bar straight back.
    // The asked-for state, not SGRTabBarMinimized(): an animated change asked for inside one of
    // Spotify's animations is itself made on the next turn, so the bar has not changed yet here.
    UIScrollView *page = sg_page;
    sg_track = (SGRMinimizeTrack){page ? page.contentOffset.y : sg_track.turn, minimized};
    sg_settlingTo = minimized;
    sg_settleLanded = SGRTabBarMinimized() == minimized;
    sg_settleUntil = CACurrentMediaTime() + kSGRSettleTime;
}

static void scrolled(UIScrollView *scrollView) {
    // Nested calls: reading adjustedContentInset or the rebuild's layout can set contentOffset again.
    if (sg_inScrolled || sg_applying) return;
    if (!NSThread.isMainThread) return;
    if ((!scrollView.isTracking && !scrollView.isDecelerating) || scrollView == sg_other) return;
    sg_inScrolled = YES;
    @try {
        // Name the scrolling page in the crash breadcrumb (throttled, class change writes at
        // once): the last diagnostics left only a track change behind a scroll crash.
        SGBreadcrumbThrottled([@"scroll.tabbarMinimize." stringByAppendingString:NSStringFromClass(scrollView.class)], 2);
        CGFloat offset = scrollView.contentOffset.y;
        if (!isfinite(offset)) return;
        if (scrollView != sg_page) {
            if (!inContainer(scrollView)) {
                sg_other = scrollView;
                return;
            }
            sg_page = scrollView;
            sg_track = (SGRMinimizeTrack){offset, SGRTabBarMinimized()};
        }
        if (CACurrentMediaTime() < sg_settleUntil) {
            // The bar's own change landing late (see applyPending) is not "some other way".
            if (SGRTabBarMinimized() == sg_settlingTo) sg_settleLanded = YES;
            else if (sg_settleLanded) sg_settleUntil = 0;
            sg_track = (SGRMinimizeTrack){offset, sg_settlingTo};
            if (scrollView.isTracking) sg_waitForTouch = NO;
            return;
        }
        // The bar changed some other way (a tab, the player): the scroll counts from here.
        if (sg_track.minimized != SGRTabBarMinimized()) {
            sg_track = (SGRMinimizeTrack){offset, SGRTabBarMinimized()};
            sg_waitForTouch = YES;
        }
        if (scrollView.isTracking) sg_waitForTouch = NO;
        UIEdgeInsets inset = scrollView.adjustedContentInset;
        CGFloat top = -inset.top, bottom = scrollView.contentSize.height + inset.bottom - scrollView.bounds.size.height;
        if (!isfinite(top) || !isfinite(bottom)) return;
        BOOL minimized = SGRMinimizeStep(&sg_track, offset, top, bottom);
        if (minimized == SGRTabBarMinimized() || (minimized && !SGEnabled(SGRKeyNavbarMinimize))) return;
        if (minimized && sg_waitForTouch) return;
        // One runloop turn later, never synchronously inside setContentOffset: rebuilding
        // the bar (layoutIfNeeded, safe-area write) re-enters scroll layout mid-tracking,
        // and the safe-area change can move contentOffset back into this hook.
        // One block for a burst of ticks, not one per tick.
        sg_pending = YES;
        sg_wantMinimized = minimized;
        if (sg_scheduled) return;
        sg_scheduled = YES;
        dispatch_async(dispatch_get_main_queue(), ^{ applyPending(); });
    } @finally {
        sg_inScrolled = NO;
    }
}

%hook UIScrollView
- (void)setContentOffset:(CGPoint)offset {
    %orig;
    scrolled(self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    sg_containerClass = NSClassFromString(@"_TtC23NavigationUI_TabBarImpl19TabBarContainerImpl");
    if (!sg_containerClass) return;
    %init;
    // queue:nil (a mainQueue observer can deadlock at launch, AGENTS.md),
    // then hop to main: the notification may post off the main thread and
    // un-minimizing is UI work.
    [NSNotificationCenter.defaultCenter addObserverForName:SGPlayerTransitionNotification object:nil queue:nil
                                                usingBlock:^(NSNotification *note) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRSetTabBarMinimized(NO, NO); });
    }];
}
