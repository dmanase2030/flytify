// The redesign's accent color in place of Spotify's green (SGRAccent.x), chosen apart from the native
// look's and stored under its own key; unset is #37F200, negative keeps Spotify's own green.
#import <UIKit/UIKit.h>

#define SGRKeyAccent @"spotifyglass.redesign.accent"   // 0xRRGGBB
// The last color picked, kept while a preset is in place so Custom brings it back.
#define SGRKeyAccentCustom @"spotifyglass.redesign.accent.custom"
// The redesign's own green until another is picked; Spotify's is a pick of its own, stored as -1.
#define SGRDefaultAccent 0x37F200

UIColor *SGRAccentColor(void);   // nil while Spotify's own green is kept
NSInteger SGRAccentRGB(void);    // the color in effect, 0xRRGGBB, Spotify's green included

// Plain checkmark (SGRPlainCheck.x): a saved song's circled tick as a plain checkmark in the accent. Off until switched
// on, read at launch.
#define SGRKeyPlainCheck @"spotifyglass.redesign.plainCheck"
// Top edge (Kit/SGREdgeEffect.x): 0 Blur, the soft scroll edge always drawn; 1 Solid, the hard
// flat band; 2 Off, no edge effect. The player's list keeps none either way. Read at launch.
#define SGRKeyTopEdge @"spotifyglass.redesign.topEdge"
BOOL SGRPlainCheckOn(void);
// The plain checkmark's view, a template image: Follow the cover (Player/PlayerCoverAccent.x) sets its tint.
#define SGRPlainCheckIdentifier @"spotifyglass.plainCheck"

// A theme (SGRAppearanceSettings.m): accent, background and font saved together under a name.
// Background: 0 black, 1 tinted by the accent (SGRNeutralField), 2 the cover's color (the field's own).
#define SGRKeyThemeName @"spotifyglass.redesign.theme.name"
#define SGRKeyThemeBackground @"spotifyglass.redesign.theme.background"

@class SGModRow;
// The theme presets of SGRAppearanceSettings.m, for the first-launch setup: names in grid order,
// each preset's accent (0xRRGGBB, -1 for Spotify's green), and applying one (accent, background,
// font and name stored together, no restart offered; the caller decides).
NSArray<NSString *> *SGRThemePresetNames(void);
NSInteger SGRThemePresetAccent(NSUInteger index);
void SGRApplyThemePreset(NSUInteger index);
// Stores an accent color picked on its own, the way the Appearance builder's Save does.
void SGRSetAccentRGB(NSInteger rgb);
NSArray<SGModRow *> *SGRAppearanceRows(void);   // the accent color, for the Appearance page
// The Appearance page's header: live preview, theme grid, the make-your-own builder and app icons.
UIView *SGRAppearanceHeader(void);
