// Loading skeletons and empty states for the redesigned pages (Appearance > Loading skeleton).
// While a page's list has nothing in it yet, the shape of the screen stands in its place --
// cards for Library, tiles for Search, shelves for Home, rows for a list -- with a shimmer
// running over it, so a slow load is never a blank black screen. If nothing arrives, the
// skeleton gives way to a clean empty state (icon, title, one line) instead of spinning
// forever. The overlay never takes touches, never blocks the page under it, and comes off
// the moment real content lands. Reduce Motion stills the shimmer.
#import <UIKit/UIKit.h>

// On until switched off; read on every watch, so the Appearance row applies at once.
#define SGRKeyLoadingSkeleton @"spotifyglass.redesign.loadingSkeleton"
BOOL SGRSkeletonOn(void);

// Watch a page's list from its layout pass: cheap and idempotent (an associated state and a
// clock check), safe to call on every pass. `kind` picks the placeholder shape and the empty
// state's words: @"home", @"library", @"search" or @"list". A nil list or the switch off
// removes any skeleton standing on the page.
void SGRSkeletonWatch(UIView *page, UIScrollView *list, NSString *kind);
