// The Home redesign, rebuilt lean (2026-12-16) after Home kept crashing on
// scroll: Spotify lays Home out, and the mod only paints. No compositional
// layout hooks, no section swap, no KVO scroll-follow, no global label
// hooks, no layoutIfNeeded or hierarchy/inset mutation inside layout, no
// stagger animations. Every styling pass is signature-cached, so an
// unchanged card, heading or header on a scroll layout pass is one compare.
// The Home redesign switch off installs none of these hooks: stock Home.
//
//     HomeSections.x   an allow list of the feed's sections, by reported
//                      height only: shortcuts, the DJ and shelves stay unless
//                      switched off; previews/suggestions only when on
//     HomeShelves.m    a shelf's identity from its heading, shelves seen lately
//     HomeSettings.m   the Home page of Mod Settings
//     HomeHeader.x     a static greeting title, avatar at the trailing edge,
//                      filter pill; signature-guarded, no scroll following
//     HomeHeadings.x   shelf headings at the Music app's size, signature-cached
//     HomeCards.x      shortcut tiles, shelf covers, the DJ card; one button
//                      layout hook, signature-cached, artwork deferred
//     HomeTiles.m      a shortcut tile tinted by its cover
//     HomeTopPicks.x   the wanted shelf's cards on a tinted surface, in place;
//                      no layout rewriting, no hooks
//     HomeRedesign.m   greeting, heading symbols, tinted shelf panels, press
//     HomePins.m       Pin to Home strip inside the feed's reserved inset
//     HomePerf.x       FLEX/debug builds only; no hooks in release
//
// Every hook installs only while Redesigned UI and the Home redesign switch
// are on. Threading: main thread only.
#import <UIKit/UIKit.h>

// The Home look (the first row of the Home page): Top picks and the color behind it, the tinted glass shortcut
// pills with their bold names, the title's glass pill with the filter menu and the page's color. Off, none of
// those hooks install and Home has the plain shortcuts and title. On until switched off; read at launch
// (SGRHomeLook).
// The new Home layer (HomeRedesign.m): the greeting header, a symbol and the accent Show all on each
// shelf's heading, a tinted panel behind each shelf, and the cards staggering in with a press spring.
// On until switched off; off, Home is as it was before it. Read at launch (SGRHomeRedesign).
#define SGRKeyHomeRedesign @"spotifyglass.redesign.home.redesign"
BOOL SGRHomeRedesign(void);
#define SGRKeyHomeLook @"spotifyglass.redesign.home.look"
BOOL SGRHomeLook(void);
// Top picks (HomeTopPicks.x): the wanted shelf's cards on a tinted surface, in place. On until switched off.
#define SGRKeyHomeTopPicks @"spotifyglass.redesign.home.topPicks"
// The shelf Top picks draws, by its identity (SGRHomeShelfIdentity); unset, the first shelf.
#define SGRKeyHomeTopPicksFrom @"spotifyglass.redesign.home.topPicksFrom"
// The Top picks surface in the cover's color. On until switched off; off, the plain surface.
#define SGRKeyHomeTopPicksColour @"spotifyglass.redesign.home.topPicksColour"
// Parts of Home hidden when set (HomeSections.x): the shortcuts grid and the DJ.
#define SGRKeyHomeHideShortcuts @"spotifyglass.redesign.home.hide.shortcuts"
#define SGRKeyHomeHideDJ @"spotifyglass.redesign.home.hide.dj"
// Parts of Home the redesign drops unless these are set: Spotify's carousel of songs to try and rate
// (Home_ContentEvaluationListElementKit) and its video and playlist previews (Discovery_MediumDensityCardKit,
// Discovery_PreviewElement).
#define SGRKeyHomeSongSuggestions @"spotifyglass.redesign.home.songSuggestions"
#define SGRKeyHomePreviews @"spotifyglass.redesign.home.previews"
// A shelf hidden when set: this prefix and the shelf's identity (SGRHomeShelfHideKey).
#define SGRKeyHomeShelfHidePrefix @"spotifyglass.redesign.home.hide.shelf."
// The shelves seen lately: identity -> the date it was last on Home (HomeShelves.m).
#define SGRKeyHomeShelvesSeen @"spotifyglass.redesign.home.shelvesSeen"

@class SGModRow;
SGModRow *SGRHomeTopPicksRow(void);
UIViewController *SGRHomeSettingsPage(void);   // for Mod Settings (App/ModSettings.x)

// HomeShelves.m. A shelf's identity is what its heading says, read off its labels after the shelf is laid out:
// the small line over the title when there is one ("More like …", for any artist), else the title ("Recents",
// an artist's name). nil while the shelf has no heading to read. Language-bound, as the headings are.
NSString *SGRHomeShelfIdentity(UIView *shelf);
// The identity a heading of these two lines gives: "More like …" for "More like" over "Chief Keef", else the title.
NSString *SGRHomeShelfIdentityFrom(NSString *small, NSString *title);
NSString *SGRHomeShelfTitle(UIView *shelf);        // the heading's title alone ("Chief Keef" under "More like")
void SGRHomeNoteShelf(NSString *identity);         // seen on Home now
NSArray<NSString *> *SGRHomeShelvesSeen(void);     // seen within 30 days, in the order first seen
NSString *SGRHomeShelfHideKey(NSString *identity);
BOOL SGRHomeShelfHidden(NSString *identity);
NSString *SGRHomeTopPicksFrom(void);               // the identity stored under SGRKeyHomeTopPicksFrom, nil for the first shelf

// HomeRedesign.m. The greeting for the time of day (HomeHeader.x draws it as the title).
NSString *SGRHomeGreeting(void);
// A shelf's symbol from its identity, for its heading and its Shelves row.
NSString *SGRHomeShelfSymbol(NSString *identity);
// Styles a shelf's heading (symbol, Show all, tinted panel); returns how far the title moves over.
CGFloat SGRHomeRedesignHeading(UIView *button, UIView *heading, UILabel *theirs, UIView *showAll, NSString *identity);
// A card's press spring and its one stagger in.
void SGRHomeRedesignCard(UIView *button);

// Whether HomeSections.x has collapsed the section in this cell.
BOOL SGRHomeSectionCollapsed(UIView *cell);
// Asks the section cell around `view` to measure again next runloop turn
// (HomeSections.x). No layout invalidation.
void SGRHomeMeasureAgain(UIView *view);

// Styles a shortcut tile (id=Shortcut.Card.Home) and keeps its picture in step with its cover (HomeTiles.m).
void SGRHomeStyleTile(UIView *tile);
// Takes a tile's styling off a button Spotify has reused for something else (a shelf card), which would wear the
// tile's surface and rim otherwise.
void SGRHomeUnstyleTile(UIView *button);
// A tile's corner radius: 14 at the default corner radius, measured off the reference's 48pt pills
// (41px at 3px/pt), continuous; it follows Appearance's Corner radius with the Kit's radii.
CGFloat SGRHomeTileRadiusValue(void);

// The surface color a cover gives a tile or a card (Kit/SGRPalette.h, +tintForImage:), kept by the image while it
// lives: from the cache at once, else worked out off the main thread. nil when the image has no bitmap to read.
// Main thread, calls back on it.
void SGRHomeTintForCover(UIImage *image, void (^completion)(UIColor *color));

// Styles a Top picks shelf card in place (HomeTopPicks.x): a rounded surface
// in the cover's color behind it. NO, and any surface taken off, outside the
// wanted shelf.
BOOL SGRHomeStyleLargeCard(UIView *card);

// Kept for callers: the large shelf is gone, so this is always NO.
BOOL SGRHomeInTopPicks(UIView *view);
// Kept for callers: every shelf keeps its own Show all now, so nil.
UIControl *SGRHomeTopPicksShowAll(NSString **title);
// The page's color from the first large card's cover (HomeHeader.x draws it behind the title, fading to black);
// nil for none.
void SGRHomeSetPageTint(UIColor *color);

// FLEX builds only (HomePerf.x): a hook takes the time as it starts and hands it back as it ends; outside
// a FLEX build Begin returns 0 and End does nothing.
typedef NS_ENUM(NSUInteger, SGRHomeProbe) {
    SGRHomeProbeSections,
    SGRHomeProbeHeader,
    SGRHomeProbeHeadings,
    SGRHomeProbeCards,
    SGRHomeProbeTiles,
    // The hooks of the Home look (HomeCards.x, HomeTopPicks.x, HomeTiles.m).
    SGRHomeProbeLabels,          // UILabel setText:/setAttributedText: hook, every call
    SGRHomeProbeLabelsMatched,   // ... the ones under a Home card or tile, which mark the button
    SGRHomeProbeFrames,          // the playing indicator's setHidden: hook (a tile's pass asked for again)
    SGRHomeProbeListAttrs,       // the page list's layoutAttributesForElementsInRect:/ForItem: hooks
    SGRHomeProbeShelfLayout,     // the shelf's layoutSubviews hook (TouchCancellingCollectionView)
    SGRHomeProbeLargeCard,       // SGRHomeStyleLargeCard
    SGRHomeProbeTint,            // SGRHomeTintForCover asks (cache misses go off the main thread)
    SGRHomeProbeFeed,            // the walk of the feed's model for the shelves' headings (HomeFeed.swift)
    SGRHomeProbeCount,
};
CFTimeInterval SGRHomeProbeBegin(void);
void SGRHomeProbeEnd(SGRHomeProbe probe, CFTimeInterval began);
