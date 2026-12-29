// The chosen background behind the redesigned pages and the mod menus, per its scope
// (SGRBackground.h). One hook on every controller's appearance and layout, classifying the page
// by what it is; with no background picked it returns at once unless a page still carries
// cleared containers to restore, so None puts the shipped look back.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "SGRBackground.h"
#import "SGRedesign.h"

static SGRBackgroundArea areaOfOne(UIViewController *controller) {
    if ([controller isKindOfClass:SGPage.class]) return SGRBackgroundAreaMenus;
    NSString *name = NSStringFromClass(controller.class);
    if ([name containsString:@"NowPlayingBar"]) return SGRBackgroundAreaOther;
    if ([name containsString:@"NowPlaying"] || [name containsString:@"PlayerViewController"])
        return SGRBackgroundAreaPlayer;
    // Home is FunkisViewController with EvoLoadableResourceViewController's feed inside it;
    // Search is BrowsePageViewController; Library's controllers carry YourLibrary.
    if ([name containsString:@"Home"] || [name containsString:@"Funkis"]
        || [name containsString:@"Library"] || [name containsString:@"YourLibrary"]
        || [name containsString:@"Search"] || [name containsString:@"BrowsePage"]
        || [name containsString:@"Discovery"] || [name containsString:@"Browse"])
        return SGRBackgroundAreaBrowse;
    return SGRBackgroundAreaOther;
}

// A child controller with a generic name inside Home/Library/Search (or the player) is
// that page for scope purposes; its containers still have to clear or they cover the
// background its parent carries.
static SGRBackgroundArea areaOf(UIViewController *controller) {
    for (UIViewController *page = controller; page; page = page.parentViewController) {
        SGRBackgroundArea area = areaOfOne(page);
        if (area != SGRBackgroundAreaOther) return area;
    }
    return SGRBackgroundAreaOther;
}

// The layout-time half of SGRApplyBackground (SGRBackground.m): frames the background
// already installed and re-clears containers only when the page's size or the setting
// changed. It never inserts, removes or reorders views -- hierarchy mutation inside
// viewDidLayoutSubviews schedules the next layout, which mutates again.
void SGRApplyBackgroundLayout(UIViewController *controller, SGRBackgroundArea area);

// Containers and system controllers are never pages: a navigation/tab/alert/picker
// controller's view is the chrome its children sit in, and clearing or backing it
// fights UIKit's own layout (and, for alerts and pickers, paints over a system
// surface). Their children still apply for themselves. System-bundle classes cover
// the rest of UIKit's controllers (activity, search, document pickers...) without
// naming each one; Spotify's and the mod's classes live in the app bundle.
static BOOL excludedController(UIViewController *controller) {
    // The now playing bar is chrome over every page, not a page: a background
    // installed in its controllers painted a sharp blurred rectangle behind
    // the title inside the glass card. Its own style (NowPlayingBar) owns it.
    if ([NSStringFromClass(controller.class) containsString:@"NowPlayingBar"]) return YES;
    if ([controller isKindOfClass:UINavigationController.class]
        || [controller isKindOfClass:UITabBarController.class]
        || [controller isKindOfClass:UIAlertController.class]
        || [controller isKindOfClass:UIImagePickerController.class])
        return YES;
    NSString *bundlePath = [NSBundle bundleForClass:controller.class].bundlePath;
    return [bundlePath hasPrefix:@"/System/"] || [bundlePath hasPrefix:@"/usr/"];
}

// Classification cached per controller: viewDidLayoutSubviews fires constantly while
// scrolling, and areaOf walks the parent chain naming every class while
// excludedController resolves a bundle path -- per layout pass, per controller.
// A controller's class does not change; its parent can (reparenting), so the area is
// re-derived on appearance and only the layout path trusts the cache.
static char kAreaKey, kExcludedKey;
static BOOL excludedCached(UIViewController *controller) {
    NSNumber *cached = objc_getAssociatedObject(controller, &kExcludedKey);
    if (cached) return cached.boolValue;
    BOOL excluded = excludedController(controller);
    objc_setAssociatedObject(controller, &kExcludedKey, @(excluded),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return excluded;
}
static SGRBackgroundArea areaCached(UIViewController *controller, BOOL refresh) {
    NSNumber *cached = objc_getAssociatedObject(controller, &kAreaKey);
    if (cached && !refresh) return (SGRBackgroundArea)cached.integerValue;
    SGRBackgroundArea area = areaOf(controller);
    objc_setAssociatedObject(controller, &kAreaKey, @(area),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return area;
}

%hook UIViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (!excludedCached(self)) SGRApplyBackground(self, areaCached(self, YES));
}
- (void)viewDidLayoutSubviews {
    %orig;
    // No background picked and nothing cleared to restore: layout passes are
    // constant while scrolling, so do not even classify the controller.
    if (!SGRBackgroundOn()) return;
    if (!excludedCached(self)) SGRApplyBackgroundLayout(self, areaCached(self, NO));
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
