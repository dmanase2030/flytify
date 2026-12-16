// The app background the user picks (Appearance, Background): their photo, the playing song's
// blurred cover, a color, or a gradient pack, behind the redesigned pages and the mod menus per
// the scope they choose. None is the shipped look and the default. Blur and dim keep text
// readable over a photo or a cover; cards go slightly translucent while one is on
// (Settings/SGPageStyle.m reads the kind and scope by key for the menus).
#import <UIKit/UIKit.h>

#define SGRKeyBackgroundKind @"spotifyglass.redesign.background.kind"
#define SGRKeyBackgroundScope @"spotifyglass.redesign.background.scope"
#define SGRKeyBackgroundBlur @"spotifyglass.redesign.background.blur"    // 0 to 100
#define SGRKeyBackgroundDim @"spotifyglass.redesign.background.dim"      // 0 to 80
#define SGRKeyBackgroundColor @"spotifyglass.redesign.background.color"  // 0xRRGGBB
#define SGRKeyBackgroundGradient @"spotifyglass.redesign.background.gradient"

typedef NS_ENUM(NSInteger, SGRBackgroundKind) {
    SGRBackgroundNone = 0,
    SGRBackgroundPhoto,
    SGRBackgroundCover,
    SGRBackgroundColor,
    SGRBackgroundGradient,
};
typedef NS_ENUM(NSInteger, SGRBackgroundScope) {
    SGRBackgroundEverywhere = 0,
    SGRBackgroundPlayerOnly,
    SGRBackgroundMenusOnly,
    SGRBackgroundBrowseOnly,   // Home, Library and Search
};
typedef NS_ENUM(NSInteger, SGRBackgroundArea) {
    SGRBackgroundAreaOther = 0,
    SGRBackgroundAreaPlayer,
    SGRBackgroundAreaMenus,
    SGRBackgroundAreaBrowse,
};

SGRBackgroundKind SGRBackgroundKindNow(void);
BOOL SGRBackgroundOn(void);
BOOL SGRBackgroundAppliesTo(SGRBackgroundArea area);
// Posted on the main thread whenever a background setting changes; pages and previews re-read.
extern NSNotificationName const SGRBackgroundDidChangeNotification;
void SGRBackgroundChanged(void);

// The gradient packs, name and its two colors (top, bottom), in picker order.
NSArray<NSString *> *SGRBackgroundGradientNames(void);

// Where the picked photo is kept, downscaled; nil photo until one is picked.
NSURL *SGRBackgroundPhotoURL(void);
BOOL SGRBackgroundHasPhoto(void);
void SGRBackgroundSavePhoto(UIImage *image);
void SGRBackgroundRemovePhoto(void);

// One background, filling its bounds: image or gradient under a dim scrim. It follows the
// playing song itself while the kind is Cover, and re-reads every setting on the change notice,
// so a page that installs one never has to rebuild it. Takes no touches.
@interface SGRBackgroundView : UIView
- (void)refresh;
@end

// Puts the background behind `controller`'s view (or takes it away) for the area the page is,
// clearing the page's scroll backgrounds so it shows through. Safe to call on every appearance
// and layout; a page the scope leaves alone is left exactly as it was.
void SGRApplyBackground(UIViewController *controller, SGRBackgroundArea area);

@class SGModRow;
// Appearance's Background row, opening its page; and the page itself.
SGModRow *SGRBackgroundRow(void);
UIViewController *SGRBackgroundPage(void);
