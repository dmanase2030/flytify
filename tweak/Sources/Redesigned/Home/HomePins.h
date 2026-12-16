// Pin to Home: hold a song, playlist, album or artist and pin it up top on Home, hold it again
// there (or in its menu) to unpin it. The pins live in defaults, newest first, at most twelve;
// Home draws them as big cards like Top picks, before Spotify's own picks, in a strip under the
// greeting that scrolls away with the page. Tapping a card opens the item through Spotify's link
// dispatcher (Shared/Navigation/Links.h), the way a link of the app's own opens.
//
// Where a pin comes from: the long-press sheet (Redesigned/ContextMenu/ContextMenuCard.x) grows a
// Pin to Home pill in its header, the entity pages' sheet the same, and the player's menu a Pin to
// Home item for the song playing. The sheet's item is known by its header (cover, title, the line
// under it) and its URI is hunted in the sheet's own model objects; no URI found, no pill, rather
// than pinning the wrong thing.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

#define SGRKeyHomePinsOn @"spotifyglass.redesign.home.pinsOn"
#define SGRKeyHomePins @"spotifyglass.redesign.home.pins"
// Posted on the main thread whenever the pins change, so Home and any open menu redraw.
extern NSString *const SGRHomePinsChangedNotification;

BOOL SGRHomePinsOn(void);
// The pins, newest first: dictionaries of uri, title, subtitle, type, and artwork (an address)
// or artworkFile (a cover kept on the phone), either of which may be missing.
NSArray<NSDictionary<NSString *, NSString *> *> *SGRHomePins(void);
BOOL SGRHomePinIsPinned(NSString *uri);

typedef NS_ENUM(NSInteger, SGRHomePinResult) {
    SGRHomePinPinned,
    SGRHomePinUnpinned,
    SGRHomePinFull,      // twelve already; nothing changed
    SGRHomePinRefused,   // no URI, or a kind Home cannot open
};
// Pins the item, or unpins it when it is pinned already. `cover` is kept on the phone when no
// artwork address is given. Haptics follow the Controls switch.
SGRHomePinResult SGRHomePinToggle(NSString *uri, NSString *title, NSString *subtitle,
                                  NSString *artwork, UIImage *cover);
void SGRHomePinsClear(void);

// The item a long-press sheet is for, read off the sheet: uri, title, subtitle, type and the
// header's cover view under @"coverView". nil when no URI can be named with confidence.
NSDictionary *SGRHomePinItemInSheet(UIViewController *sheet);

// Lays the pinned strip out on the Home page under its header and gives the feed room for it;
// called from the header's layout pass. No pins or the switch off: the strip goes and the feed
// gets its room back.
void SGRHomePinsLayout(UIView *page, UIView *header, UIScrollView *feed);
