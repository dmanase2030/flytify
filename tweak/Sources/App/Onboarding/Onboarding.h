// Onboarding: the first-launch setup over Home (Tour.m, SGSavedSongs.m). A loading screen of
// the user's own saved-song covers (tap to skip, about two seconds at most), then five
// skippable steps in flat black built around each user's saved and most-played songs
// (harvested in-app: playing/last track, Home pins, Listening stats tops, Home shelf covers;
// sample set only for an empty library): Welcome, Pick your look (the redesign, offered first
// on iOS 26, or Spotify's own look, Top edge, and a No ads switch that turns Hide ads, Hide
// upsells and Spoof Premium on together; off leaves them alone), Make it yours (theme, accent
// and automatic accent, background, cover style, font and lyrics text style under a live
// preview of their top song), Player & lock screen (mini player style, artwork look, New
// background each song), and a Done summary ending in the restart offer. Skip on
// every step and swipe-down both mark it seen and keep only the picks already made. An install that
// already had the welcome tour never sees it. After an update instead, a What's new sheet lists what
// the version brought. The Mod page offers Replay setup and What's new again.
#import <UIKit/UIKit.h>

#define SGKeyOnboardingSeen @"spotifyglass.onboarding.seen"
// The first-launch setup flow (Tour.m) has been finished or skipped. An install that already
// had the welcome tour gets this set silently, so setup never interrupts an existing user.
#define SGKeySetupSeen @"spotifyglass.setup.seen"
// The version whose What's new was last shown, or skipped because the tour came first.
#define SGKeyWhatsNewSeen @"spotifyglass.whatsnew.seen"

// Presents the tour over the top of the app; does nothing while it is already up.
void SGShowOnboarding(void);
// The tour or What's new holds the screen; other sheets wait for it (App/About).
BOOL SGOnboardingShowing(void);

// WhatsNew.m: the sheet shown on the first load of every new version. Its highlight rows are curated
// per version in WhatsNew.m (newest first, an entry added on every release); a build with no entry of
// its own shows the newest entry, so the sheet always shows. SGWhatsNewChanges is the CHANGELOG.md
// fallback, read through App/About/Update.m's parser.
@class SGUpdateChange;
NSArray<SGUpdateChange *> *SGWhatsNewChanges(void);
void SGShowWhatsNew(void);
BOOL SGWhatsNewShowing(void);

// Environment.m: what about the install can work against the mod. Said once per install state, a few
// seconds after Spotify comes up and behind the tour, What's new and the signing sheet, and kept as
// warning rows at the top of Mod Settings while it lasts.
// The Spotify versions Flytify knows. Supported ones are tested as long as the one it is made for, which comes
// first and whose flag table it reads. Likely ones are expected to work but have not been device-tested yet,
// so they are not called supported. Neither gets the install warning, and About notes "likely works" after
// the second. A new version goes in one list, and moves to supported once it has been tested on a phone;
// the warning's text and About follow.
#define SGSpotifyMadeFor @"9.1.78"
#define SGSpotifySupportedVersions @[SGSpotifyMadeFor, @"9.1.88", @"9.1.90"]
#define SGSpotifyLikelyWorksVersions @[@"9.1.92", @"9.1.94", @"9.1.98", @"9.2.0", @"9.2.2", @"9.2.4", @"9.2.6"]
@class SGModRow;
// SGEeveeSpotifyInjected() is Shared/Lyrics/Lyrics.h's.
NSString *SGSpotifyVersion(void);
NSArray<SGModRow *> *SGEnvironmentWarningRows(void);
void SGCheckEnvironmentOnce(void);

// The tour's prominent glass button.
UIButton *SGOnboardingButton(NSString *title);
