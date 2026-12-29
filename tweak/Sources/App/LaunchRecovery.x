// Launch recovery and stored-value repair.
//
// A mod theme writes appearance settings (accent, background, font, radius, cover
// style, bar style...). If a stored value is out of range or unreadable, the app
// must still open to something usable: values are clamped/repaired here at launch
// (read-time clamps elsewhere cover the rest), a launch that never got going is
// followed by one with appearance reset to defaults, and a watchdog strips any
// Flytify veil/skeleton overlay that outlived its page and un-hides the tab bar.
#import "Core/SGCore.h"
#import <objc/runtime.h>

static NSString *const kLaunchMark = @"spotifyglass.launch.starting";

// key -> [min, max]; every numeric appearance key a mod install can write, plus
// the background picker's. Clamped in place so a bad stored value is gone, not
// just ignored once.
static NSDictionary<NSString *, NSArray<NSNumber *> *> *clampTable(void) {
    return @{
        @"spotifyglass.redesign.cornerRadius": @[@0, @28],
        @"spotifyglass.redesign.theme.background": @[@0, @2],
        @"spotifyglass.font": @[@0, @7],
        @"spotifyglass.redesign.coverStyle": @[@0, @4],
        @"spotifyglass.redesign.lyricsTextStyle": @[@0, @8],
        @"spotifyglass.redesign.nowPlayingBar.style": @[@0, @5],
        @"spotifyglass.redesign.nowPlayingBar.height": @[@0, @2],
        @"spotifyglass.redesign.nowPlayingBar.progress": @[@0, @4],
        @"spotifyglass.redesign.nowPlayingBar.coverShape": @[@0, @4],
        @"spotifyglass.redesign.background.kind": @[@0, @4],
        @"spotifyglass.redesign.background.scope": @[@0, @3],
        @"spotifyglass.redesign.background.blur": @[@0, @100],
        @"spotifyglass.redesign.background.dim": @[@0, @80],
        @"spotifyglass.redesign.background.gradient": @[@0, @5],
    };
}

static void repairStoredValues(BOOL resetAppearance) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    for (NSString *key in clampTable()) {
        if (![store objectForKey:key]) continue;
        NSInteger value = [store integerForKey:key];
        NSInteger lo = clampTable()[key][0].integerValue;
        NSInteger hi = clampTable()[key][1].integerValue;
        NSInteger clamped = MIN(hi, MAX(lo, value));
        if (clamped != value) {
            [store setInteger:clamped forKey:key];
            SGLog(@"launch: repaired %@ %ld -> %ld", key, (long)value, (long)clamped);
        }
    }
    // A near-black accent on a black field is unreadable however it got stored
    // (a light theme's accent, a hand-edited defaults file): drop it so the
    // default accent stands. -1 is the explicit Spotify-green pick; keep it.
    for (NSString *key in @[@"spotifyglass.accent", @"spotifyglass.redesign.accent"]) {
        if (![store objectForKey:key]) continue;
        NSInteger rgb = [store integerForKey:key];
        if (rgb == -1) continue;
        NSInteger brightest = MAX(MAX((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF), rgb & 0xFF);
        if (rgb < 0 || brightest < 76) {
            [store removeObjectForKey:key];
            SGLog(@"launch: dropped unreadable accent %@ (%ld)", key, (long)rgb);
        }
    }
    if (resetAppearance) {
        // The last launch never got going: appearance back to shipped defaults
        // so this one opens readable. Only appearance keys; nothing else moves.
        for (NSString *key in @[@"spotifyglass.redesign.background.kind",
                                @"spotifyglass.redesign.theme.background",
                                @"spotifyglass.redesign.theme.name",
                                @"spotifyglass.font"]) {
            [store removeObjectForKey:key];
        }
        SGLog(@"launch: previous launch did not get going, appearance reset to defaults");
    }
}

// Strip Flytify overlays that outlived their page (veil, skeleton sheet) and
// make sure the tab bar chain is visible. Tagged views only: Spotify's own
// views are never removed here.
static void stripStaleOverlays(UIView *view, NSInteger depth) {
    if (depth > 14) return;
    for (UIView *child in view.subviews.copy) {
        NSString *tag = child.accessibilityIdentifier;
        if ([tag isEqualToString:@"flytify.fieldVeil"] ||
            [tag isEqualToString:@"flytify.skeletonOverlay"]) {
            [child removeFromSuperview];
            SGLog(@"launch: watchdog removed a stale %@", tag);
            continue;
        }
        if ([child isKindOfClass:UITabBar.class]) {
            for (UIView *link = child; link; link = link.superview) {
                if (link.hidden) link.hidden = NO;
                if (link.alpha < 0.05) link.alpha = 1;
                if ([link isKindOfClass:UIWindow.class]) break;
            }
        }
        stripStaleOverlays(child, depth + 1);
    }
}

static void watchdog(void) {
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        stripStaleOverlays(window, 0);
    }
}

%ctor {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    BOOL previousHung = [store boolForKey:kLaunchMark];
    repairStoredValues(previousHung);
    [store setBool:YES forKey:kLaunchMark];
    // The mark comes off once the main queue has run for a while, or as the app
    // first leaves the front (only a responsive main thread is told). A launch
    // stuck on a black screen that the user force-quits keeps the mark, so the
    // next launch resets appearance. The watchdog runs either way.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ watchdog(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        watchdog();
        [store removeObjectForKey:kLaunchMark];
    });
    __block id token = [NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationWillResignActiveNotification
                    object:nil queue:nil
                usingBlock:^(NSNotification *note) {
                    [NSNotificationCenter.defaultCenter removeObserver:token];
                    [store removeObjectForKey:kLaunchMark];
                }];
}
