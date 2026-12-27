// What's new goes up the first time Home appears on a version that has not shown it, not at
// launch: a fresh sideload lands on the login screen first, and a sheet over that is wrong. A
// moment after, so Home has drawn under the glass. Any version change counts, upgrade or
// downgrade; dismissing the sheet marks the version seen, so the same version never reshows.
#import "Core/SGCore.h"
#import "WhatsNew.h"

static BOOL newVersion(void) {
    return ![[NSUserDefaults.standardUserDefaults stringForKey:SGKeyWhatsNewSeen] isEqualToString:@(SG_VERSION)];
}

%hook _TtC19Home_FunkisPageImpl20FunkisViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (newVersion()) SGShowWhatsNew();
        });
    });
}
%end

%ctor {
    SGCheckEnvironmentOnce();
    if (!newVersion()) return;
    %init;
    SGRequireClasses(@[@"_TtC19Home_FunkisPageImpl20FunkisViewController"]);
}
