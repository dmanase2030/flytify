// Dev Mode: the Advanced page for bug reports and recovery. Off until switched on
// (spotifyglass.dev.mode, persisted); while off the page shows only its own toggle,
// while on it shows the real tools -- diagnostics, breadcrumbs, build facts, flag
// overrides, backup, cache and data clearing, restart and replays. Every row is
// wired to the same code the Mod page and the feature pages use; nothing is a stub.
#import <UIKit/UIKit.h>

#define SGKeyDevMode @"spotifyglass.dev.mode"
BOOL SGDevModeOn(void);
UIViewController *SGDevModePage(void);
