// The chosen background behind the redesigned pages and the mod menus, per its scope
// (SGRBackground.h). One hook on every controller's appearance and layout, classifying the page
// by what it is; with no background picked it returns at once unless a page still carries
// cleared containers to restore, so None puts the shipped look back.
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
    if ([controller isKindOfClass:UINavigationController.class]
        || [controller isKindOfClass:UITabBarController.class]
        || [controller isKindOfClass:UIAlertController.class]
        || [controller isKindOfClass:UIImagePickerController.class])
        return YES;
    NSString *bundlePath = [NSBundle bundleForClass:controller.class].bundlePath;
    return [bundlePath hasPrefix:@"/System/"] || [bundlePath hasPrefix:@"/usr/"];
}

%hook UIViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (!excludedController(self)) SGRApplyBackground(self, areaOf(self));
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (!excludedController(self)) SGRApplyBackgroundLayout(self, areaOf(self));
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
