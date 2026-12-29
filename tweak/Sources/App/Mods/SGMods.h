// The Mod tab: a Spicetify-style marketplace inside Mod Settings. The catalog
// (SGModCatalog.m) is curated and credited; installing a theme applies its palette through
// Appearance, a snippet or extension flips the Flytify setting that does the same job, and a
// mod with no equivalent yet installs into My Mods marked as coming in a later beta.
#import <UIKit/UIKit.h>

// Every catalog mod as a dictionary: id, name, author, type, url, license, desc, idea, ios,
// ios_version, colors, stars, action (theme/set/open/later), settings, needs_restart, note.
NSArray<NSDictionary *> *SGModCatalog(void);

// The Mod tab page (Marketplace, My Mods and Create in one page, chips on top).
UIViewController *SGModsPage(void);
