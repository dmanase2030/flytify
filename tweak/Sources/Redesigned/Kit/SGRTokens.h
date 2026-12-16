// The redesign's design tokens: every redesigned screen takes its colors, type, spacing, radii and
// motion from here, so the screens read as one app and nothing is tuned per screen by hand.
//
// Colors are white over the artwork field (SGRField.h), whose color is kept dark enough that
// SGRPrimary and SGRSecondary both pass WCAG AA on it. Type is the system font (SF Pro) sized by the
// text style and capped, since Spotify's pages lay out for a fixed header height. Motion is springs,
// critically damped for layout and a little bounce for press feedback; under Reduce Motion both
// become instant without a host; SGRAnimateLayout crossfades its host instead. Crossfades, responses
// and exits stay, a fade not being motion.
//
// Threading: the constants and the colors are safe anywhere; fonts, SGRAnimate and the
// accessibility reads are main thread only.
#import <UIKit/UIKit.h>

extern const CGFloat SGRSideMargin;      // 16, the page's side margin
extern const CGFloat SGRGrid;            // 8, every gap is a multiple of it
// Corner radius (Appearance): the card radius, 0 to 28, 16 as the redesign shipped. The other
// radii keep their share of it, so at 16 every one is the value it always was (artwork 12, cover
// 8, thumb 6) and at 0 the redesign is square. Read on every call; the rows and cards take it up
// as they lay out, and the Appearance page offers the restart for the rest.
#define SGRKeyCornerRadius @"spotifyglass.redesign.cornerRadius"
CGFloat SGRCornerRadius(void);   // the stored card radius, kept within 0 to 28
CGFloat SGRRadiusScale(void);    // SGRCornerRadius over 16, for a radius of a screen's own
CGFloat SGRRadiusArtworkValue(void);  // 12 at the default, the player's cover
CGFloat SGRRadiusCardValue(void);     // the stored radius itself, a content card
CGFloat SGRRadiusCoverValue(void);    // 8 at the default, a release cover in a list
CGFloat SGRRadiusThumbValue(void);    // 6 at the default, a row's thumbnail up to 64pt

// Cover size (Appearance): 0 Small, 1 Medium (as shipped), 2 Large, for a list row's cover.
// Spotify lays most row covers out itself, so those are scaled about their center where they sit
// (SGRApplyRowCoverSize, called from the layout pass that already styles the row); a cover the
// Kit lays out takes SGRRowCoverScale on its side instead. Read on every call.
#define SGRKeyCoverSize @"spotifyglass.redesign.coverSize"
CGFloat SGRRowCoverScale(void);              // cover size and row size together
// Row size (Appearance, Settings/SGPageStyle.h owns the keys): 0.8 to 1.4, 1.1 as shipped now,
// scaling a list row's cover, title, subtitle and padding together, mod menus included.
CGFloat SGRRowSizeScale(void);
BOOL SGRModMenuRowsOn(void);
// Font size (Appearance, Settings/SGPageStyle.h owns the key): text scale, composed with Row
// size and clamped; SGRFont applies it to every redesigned label.
CGFloat SGRFontSizeScale(void);
CGFloat SGRTextScale(void);
// Glass blur (Appearance): 0 Light, 1 Medium (as shipped), 2 Strong, for the tab bar, the mini
// player and sticky headers. Read as glass shapes are made and remade on the change notice.
#define SGRKeyGlassBlur @"spotifyglass.redesign.glassBlur"
NSInteger SGRGlassBlur(void);
void SGRApplyRowCoverSize(UIView *cover);    // nil-safe; Medium is the identity
extern const CGFloat SGRGlassCircleSize; // 44, a round glass behind a top bar button
extern const CGFloat SGRActionHeight;    // 48, a button of the action row under a hero
extern const CGFloat SGRActionSpacing;   // 12, between the buttons of an action row
extern const CGFloat SGRGlassSpacing;    // 16, how near two glass shapes merge in one container
extern const NSTimeInterval SGRCrossfade;   // 0.35, a new image or field color fading in

UIColor *SGRPrimary(void);      // white
UIColor *SGRSecondary(void);    // white 65%, 80% with Increase Contrast
UIColor *SGRTertiary(void);     // white 40%, 60% with Increase Contrast
UIColor *SGRAccent(void);       // the accent color of Appearance, else Spotify's green
UIColor *SGRNeutralField(void); // #121212, the field before a color arrives; SGRAmoled.x turns it black
// Where glass cannot be (Reduce Transparency), the shape it would have had: white 16% over the field.
UIColor *SGRSolidGlassFill(void);
// A content surface on the field (a card), a step lighter than the field it sits on.
UIColor *SGRElevated(UIColor *field);
// The line between two rows of a list, drawn a pixel thick from the text's leading edge: white 12%, 20% with
// Increase Contrast. Never a border around anything -- the redesign's surfaces are told apart by their fill.
UIColor *SGRHairline(void);

// The system font at the size `style` has for the current content size category, but never larger
// than it has at `largest`, in `weight`. Callers re-ask on traitCollectionDidChange:.
UIFont *SGRFont(UIFontTextStyle style, UIFontWeight weight, UIContentSizeCategory largest);
// The same font with digits of one width, so a time or a count does not twitch as it changes.
UIFont *SGRMonospacedDigitsFont(UIFont *font);

BOOL SGRReduceMotion(void);
BOOL SGRReduceTransparency(void);
BOOL SGRIncreaseContrast(void);

typedef NS_ENUM(NSInteger, SGRMotion) {
    SGRMotionLayout,   // a spring with no overshoot, for anything moving or resizing
    SGRMotionPress,    // a spring with a little bounce, for press feedback
    SGRMotionFade,     // an ease in and out over SGRCrossfade, kept under Reduce Motion
    // A strong ease out over 0.2 s, for what comes back or opens at a touch: the eye is on it from the
    // first frame. Kept under Reduce Motion like a fade, so only alpha, color and a glass effect go in it.
    SGRMotionRespond,
    // An ease out over 0.15 s, for what goes once the finger has let it go (the hold's 2x badge): nothing is
    // watched on its way out. Kept under Reduce Motion like a fade.
    SGRMotionExit,
    // A spring with no overshoot over 0.34 s, for the tab bar minimizing and expanding with the now playing card:
    // it happens many times a session, so it is quicker than a layout spring. At once under Reduce Motion.
    SGRMotionBar,
};
// Runs `animations` with the motion's timing, or at once under Reduce Motion (except a fade, a response or an exit), and
// always calls `completion`. Only transform, alpha and color belong in it while a page scrolls.
void SGRAnimate(SGRMotion motion, void (^animations)(void), void (^completion)(BOOL finished));

// Layout with an explicit host: Reduce Motion crossfades the old and new layout in place.
void SGRAnimateLayout(UIView *host, void (^animations)(void), void (^completion)(BOOL finished));
