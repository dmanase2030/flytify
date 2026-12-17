// The Library redesign: Spotify's Your Library kept, with its controllers, its list and its rows, decluttered
// to a library on black and restyled from the Kit. Its settings are the Library page of Mod Settings
// (LibrarySettings.m).
//
//     LibraryHeader.x   the header the way Home and Search have theirs: a large title at the leading edge, the
//                       avatar at the trailing edge and the search and create buttons before it. A folder opened
//                       from the library is the same header, its back button and its own controls kept
//     LibraryGrid.x     the Library redesign switch's work on the page: the grid/list toggle in the header and
//                       the layout it picks (big-cover cards or rows, either way Spotify's own cells), the
//                       shortcut row at the top of the list (Liked Songs, Recents where Spotify offers it,
//                       Downloads and Albums) and the filter chips on glass with the chosen one in the accent
//     LibraryRows.x     every row and grid card: the artwork at the Kit's radius with continuous corners, a
//                       circular one left round, and a hairline between the rows; in the grid a row's cell is
//                       drawn as a card (its cover big, its title and kind under it) and in the list a card's
//                       cell as a row, the cell itself and its taps, swipe and long press staying Spotify's
//     LibrarySearch.x   the search inside the library: its field a glass capsule, the way the Search tab's is
//                       (Redesigned/Navbar/SearchField.x)
//     LibrarySettings.m the Library page of Mod Settings: the Library redesign switch and the layout it starts in
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI).
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The Library redesign (LibrarySettings.m): the grid/list toggle and its big-cover grid, the shortcut row and
// the accent on the chosen filter chip. On until switched off; off, the Library is as it was before it (the
// header, rows and search field above, Spotify's own layout and chips). Read at launch (SGRLibraryRedesignOn).
#define SGRKeyLibraryRedesign @"spotifyglass.redesign.library.redesign"
BOOL SGRLibraryRedesignOn(void);
UIViewController *SGRLibrarySettingsPage(void);   // for Mod Settings (App/ModSettings.x)

// Library style: Apple Music-like (category rows with an edit mode over a Recently Added grid,
// playlist and album covers left exactly Spotify's own) or Flytify (the shortcut row). Read as the
// page lays out, so a change applies on the next pass.
#define SGRKeyLibraryStyle @"spotifyglass.redesign.library.style"
#define SGRKeyLibraryCategoryOrder @"spotifyglass.redesign.library.categories.order"
#define SGRKeyLibraryCategoryHidden @"spotifyglass.redesign.library.categories.hidden"
BOOL SGRLibraryAppleStyleOn(void);

// Grid or list, the toggle in the header and the Library page's layout row both writing it: grid until
// switched to list, read as the page lays out, so a change applies at once and no restart is offered for it.
#define SGRKeyLibraryGrid @"spotifyglass.redesign.library.grid"
BOOL SGRLibraryGridMode(void);

// The list of every library page (trees/clean/library/03.txt:25).
extern NSString *const SGRLibraryListIdentifier;

// LibraryHeader.x. The scrim Spotify lays behind a library header taken out, so the soft scroll edge
// (Kit/SGREdgeEffect.x) is what keeps the header clear of the list under it. A header without one is left
// alone; the folder's has none.
void SGRLibraryClearScrim(UIView *header);

// LibraryGrid.x, called from the header's layout pass with the page and its header: marks the page's list for
// the layout the toggle picks and keeps the shortcut row (root page only) and the chips styled. Nothing
// while the Library redesign switch is off.
void SGRLibraryLayoutPage(UIView *page, UIView *header, BOOL root);
// The grid/list toggle in the root header, placed before the trailing controls whose leading edge is
// `trailing`, on the header row's `middle`; answers the edge the title may run to. Called from every pass
// that places the controls, so it is cheap; with the redesign off it answers `trailing`.
CGFloat SGRLibraryPlaceToggle(UIView *header, CGFloat trailing, CGFloat middle);
