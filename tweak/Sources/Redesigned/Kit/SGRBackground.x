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

%hook UIViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SGRApplyBackground(self, areaOf(self));
}
- (void)viewDidLayoutSubviews {
    %orig;
    SGRApplyBackground(self, areaOf(self));
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
