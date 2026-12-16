// The Search redesign: Spotify's Browse page (the Search tab before anything is typed) kept, with its controllers,
// list and cards, decluttered to the categories on black and restyled from the Kit, and the full screen search it
// opens (recent searches and results) given the same rows the album page has. Its settings are the Search page of
// Mod Settings (SearchSettings.m). The glass search field is the Navbar part's (Redesigned/Navbar/SearchField.x),
// which takes the accent while the Search redesign switch is on.
//
//     SearchSections.x  an allow list of the page's cells: the category cards stay; the watch feed carousels
//                       (Playlists you can watch, Explore episodes for you), promos and any new kind collapse, and the
//                       cards below move up by the spacing the collapsed ones leave
//     SearchPage.x      the header the way Home has it: a large title, the avatar at the trailing edge, no camera, no
//                       scrim; and the page's layout pass, which measures that spacing
//     SearchCards.x     each category card as Liquid Glass tinted by its own color, at the card radius, giving under a press
//     SearchResults.x   recent searches as cards and result rows the album rows' way, in the full screen search
//     SearchSettings.m  the Search page of Mod Settings: the Search redesign switch
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI).
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The Search redesign (SearchSettings.m): the category tiles on their cover art, the accent in the glass search
// field and before the title, recent searches as cards, and result rows with the playing track's equalizer and
// accent title. On until switched off; off, Search is as it was before it (the decluttered Browse page, its tinted
// glass cards and the plain glass field). Read at launch (SGRSearchRedesignOn).
#define SGRKeySearchRedesign @"spotifyglass.redesign.search.redesign"
BOOL SGRSearchRedesignOn(void);
UIViewController *SGRSearchSettingsPage(void);   // for Mod Settings (App/ModSettings.x)

// The page's list (trees/clean/search/01.txt:24).
extern NSString *const SGRSearchListIdentifier;

// SearchSections.x: measures how far the cards sit below the top of the list because of the sections collapsed above
// them, and moves every cell of the list up by that much. Cheap to call on every layout pass of the page.
void SGRSearchCloseGap(UICollectionView *list);
