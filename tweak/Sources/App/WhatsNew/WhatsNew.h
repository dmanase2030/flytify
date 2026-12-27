// What's new and the install check: what the mod says for itself when a version first loads and
// when the install can work against it. There is no first-launch setup; a fresh install lands in
// the redesigned UI (Core/SGUIMode.m) and picks its look in Mod Settings.
#import <UIKit/UIKit.h>

// The version whose What's new was last shown.
#define SGKeyWhatsNewSeen @"spotifyglass.whatsnew.seen"

// WhatsNew.m: the sheet shown on the first load of every new version. Its highlight rows are curated
// per version in WhatsNew.m (newest first, an entry added on every release); a build with no entry of
// its own shows the newest entry, so the sheet always shows. SGWhatsNewChanges is the CHANGELOG.md
// fallback, read through App/About/Update.m's parser. The Mod page offers it again.
@class SGUpdateChange;
NSArray<SGUpdateChange *> *SGWhatsNewChanges(void);
void SGShowWhatsNew(void);
// What's new holds the screen; other sheets wait for it (App/About).
BOOL SGWhatsNewShowing(void);

// Environment.m: what about the install can work against the mod. Said once per install state, a few
// seconds after Spotify comes up and behind What's new and the signing sheet, and kept as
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
