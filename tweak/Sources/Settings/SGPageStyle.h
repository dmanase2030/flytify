// The look of every page of the mod's, in the dark appearance: grouped cards of #1c1c1e on black, titles over gray
// subtitles in Spotify's typeface, uppercase section headers and notes, a white SF Symbol on a monochrome
// rounded tile leading every row, gray chevrons, switches in the look's accent color. No emoji anywhere in
// the settings UI: rows carry icons, not pictures in their titles. The text follows Dynamic Type through
// the accessibility sizes, and the app font of Shared/Fonts.
#import <UIKit/UIKit.h>

UIColor *SGGrey(void);   // the secondary label's gray
UIColor *SGGreen(void);
UIColor *SGOnAccent(void); // black or white text on the accent
UIColor *SGAccentMark(void); // a visible accent mark on a dark card
UIColor *SGRed(void);
UIColor *SGPageBackground(void);
UIColor *SGPink(void);   // #ff5c8a, the mod menus' accent: switches, ticks, tap highlight
UIColor *SGCard2Background(void); // #2c2c2e, tiles, chips, picker options
UIColor *SGLineColor(void);       // #2c2c2e, hairlines between rows of a card
// Row size (Appearance): 80 to 140, stored as a percent, 110 as shipped now. Scales the mod
// menus' icon tile, title, subtitle and row padding, and list rows across the redesign.
#define SGKeyRowSize @"spotifyglass.redesign.rowSize"
CGFloat SGRowSizeScale(void);
// Mod menu rows (Appearance): list rows across the redesign wear the mod menus' grouped card
// look. On until switched off.
#define SGKeyModMenuRows @"spotifyglass.redesign.modMenuRows"
BOOL SGModMenuRowsOn(void);
// Font size (Appearance): 80 to 130, stored as a percent, 100 as shipped. Text only; it composes
// with Row size and the pair is clamped so neither slider can make rows unreadable.
#define SGKeyFontSize @"spotifyglass.redesign.fontSize"
CGFloat SGFontSizeScale(void);
CGFloat SGTextScale(void);   // Row size and Font size together, clamped 0.75 to 1.55
// Whether a chosen app background (Redesigned/Kit/SGRBackground.h, read by key here) sits behind
// the mod menus: cards go slightly translucent and the page background clears for it.
BOOL SGMenuBackgroundOn(void);
UIColor *SGCardBackground(void);
UIFont *SGTitleFont(void);      // a row's title and value, 13pt
UIFont *SGSubtitleFont(void);   // subtitles, section headers, footers and notes, 11pt
// Both grow through the accessibility sizes with no cap. A control beside a row's title, or text inside a
// drawing of fixed size, caps its copy so the title keeps its room.
UIFont *SGCappedFont(UIFont *font, CGFloat largest);
BOOL SGAccessibilityTextSize(void);   // an accessibility size, where a row's value goes under its title
// A slider row's text, laid out by hand: the title with its value at the trailing edge, or at the accessibility
// sizes the title wrapped across the row with the value under it, then the subtitle when it has one. The
// layout returns the y under the text; the height is the same text measured at the same width.
CGFloat SGSliderTextHeight(NSString *title, NSString *subtitle, CGFloat width);
CGFloat SGLayOutSliderText(UILabel *title, UILabel *value, UILabel *subtitle, CGFloat x, CGFloat y, CGFloat width);
// Takes the 13pt title font off Spotify's own settings list, once, for the Mod Settings row the mod adds to it
// (App/ModSettings.x), which reads as one of Spotify's rows; SGSpotifyListFont hands it out.
void SGAdoptFonts(UIView *list, UIView *exclude);
UIFont *SGSpotifyListFont(void);

UIImageView *SGSymbolView(NSString *name, CGFloat size, UIImageSymbolWeight weight, CGFloat box);
// The SF Symbol a settings row carries when its page set none, picked from the row's title by topic
// (appearance, lyrics, player, privacy...), with slider.horizontal.3 for anything unmatched. Every
// name is available on iOS 16.1, the native look's floor.
NSString *SGSymbolForTitle(NSString *title);
// A white symbol on a monochrome rounded tile, the leading icon of every settings row. The tile is
// the same whatever `color` a row asked for, so the menus read as one surface; a symbol this iOS does
// not have draws the fallback instead of a blank tile.
UIImage *SGTileImageTinted(NSString *symbol, UIColor *color);
UIImage *SGTileImage(NSString *symbol);
// The same tile around a glyph that is not an SF Symbol (a tab's own icon), tinted `glyphColor`.
UIImage *SGTileImageWithGlyph(UIImage *glyph, UIColor *glyphColor);
// The chevron of a row that opens a page, in the tertiary label's gray.
UIImageView *SGChevronView(void);
// Tokify-style scalloped seal: accent badge behind a row's symbol, and the seal toggle that
// replaces the switch in Mod Settings (outline when off, accent-filled with a check when on).
UIImage *SGSealCheckImage(BOOL on);
@interface SGSealToggle : UIControl
@property (nonatomic) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end
// The separator inset of a row led by a tile, so the hairline starts under the title as in Settings.
extern const CGFloat SGTileRowInset;
// A gray note in a wrapper view, for a table header or footer; SGFitNote sizes it to its text.
UIView *SGNote(NSString *text);
void SGFitNote(UITableView *table, UIView *wrapper, CGFloat top, CGFloat bottom);
// The now playing bar and the tab bar float over the content, so a page insets itself under them.
void SGInsetForBars(UITableView *table);

CGFloat SGSectionHeaderHeight(void);   // grows with the header's text
extern const CGFloat SGSectionGap;   // above a section with no header, so its card does not touch the one before
// The shared settings row: icon tile, title, subtitle on a dark card, separator lined up under the
// title. A nil symbolName picks the row's icon from its title (SGSymbolForTitle); an empty one draws
// no tile, for the rows that already carry their own picture (a tab icon's preview, a text field).
void SGFillCell(UITableViewCell *cell, NSString *title, NSString *subtitle, UIColor *color, NSString *symbolName);
// Adds the pink "New" pill after a filled cell's title (SGModRow.isNew). The pill is a text
// attachment, so it wraps and scales with the title and never crowds the accessory.
void SGMarkCellNew(UITableViewCell *cell, NSString *title, UIColor *color);
void SGStyleSegmented(UISegmentedControl *control); // mockup seg: #0d0d0f track, #48484a selected
UIView *SGSectionHeader(UITableView *table, NSString *title);
// Mockup page header: 32pt heavy title, 14pt gray subtitle, 16pt side margins.
UIView *SGPageTitleHeader(NSString *title, NSString *subtitle);
UIView *SGPageTitleHeaderIndexed(NSString *title, NSString *subtitle, NSString *indexText);
CGFloat SGPageTitleHeaderHeight(NSString *subtitle, CGFloat width);
void SGFitPageTitleHeader(UITableView *table, UIView *header, NSString *subtitle);
UIView *SGSectionFooter(UITableView *table, NSString *text);
CGFloat SGSectionFooterHeight(UITableView *table, NSString *text);
UITableViewCell *SGDequeueCell(UITableView *table, NSString *identifier);
// Marks a cell as one of the mod's own menu rows, so the redesign's generic row styler
// (Redesigned/Kit/SGRModMenuRows.x) leaves it alone: those rows already wear the grouped
// card, and carding them again inside contentView left the switch/chevron outside the card
// and scaled the text a second time. SGFillCell and SGDequeueCell mark every cell they touch.
void SGMarkModCell(UITableViewCell *cell);
BOOL SGIsModCell(UIView *cell);

void SGOpenURL(NSString *url);
extern NSString *const SGRepoURL;
// The controller on top of the key window, through whatever is presented over it.
UIViewController *SGTopController(void);
