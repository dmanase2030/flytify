// The chosen background behind the redesigned pages and the mod menus, per its scope
// (SGRBackground.h). One hook on every controller's appearance and layout, classifying the page
// by what it is; with no background picked it returns at once and nothing is touched.
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "SGRBackground.h"
#import "SGRedesign.h"

static SGRBackgroundArea areaOf(UIViewController *controller) {
    if ([controller isKindOfClass:SGPage.class]) return SGRBackgroundAreaMenus;
    NSString *name = NSStringFromClass(controller.class);
    if ([name containsString:@"NowPlayingBar"]) return SGRBackgroundAreaOther;
    if ([name containsString:@"NowPlaying"] || [name containsString:@"PlayerViewController"])
        return SGRBackgroundAreaPlayer;
    if ([name containsString:@"Home"] || [name containsString:@"Library"]
        || [name containsString:@"Search"] || [name containsString:@"Discovery"]
        || [name containsString:@"Browse"] || [name containsString:@"Funkis"])
        return SGRBackgroundAreaBrowse;
    return SGRBackgroundAreaOther;
}

%hook UIViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (SGRBackgroundOn()) SGRApplyBackground(self, areaOf(self));
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (SGRBackgroundOn()) SGRApplyBackground(self, areaOf(self));
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
