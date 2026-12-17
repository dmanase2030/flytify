// Search redesign: each category card as Liquid Glass tinted by its own color. Under the glass, the card's color runs
// diagonally from itself at the top leading corner to a darker shade of it at the bottom trailing one; the glass is the
// clear style with that color at 35% for its tint, so its rim catches the color and its body stays as vivid as
// Spotify's card. The cover and the title stay Spotify's, over the glass. The card takes the card radius, continuous;
// the title moves in with it; and the card gives a little under a press, which Spotify showed by darkening the color
// the glass now covers. Picked on the iOS 27 simulator against plain tinted glass (flat on black), regular glass over
// the color (muddy) and the cover under clear glass (smeared), 2026-09-17.
//
// With the Search redesign switch on (SearchSettings.m, on until switched off) the tile wears its own cover art
// instead: the picture Spotify puts at the trailing edge runs across the whole tile under a dark scrim that is
// heaviest behind the title, the glass tint drops so the art reads through it, and Spotify's turned copy of the
// cover goes by alpha so the picture is not on the tile twice. A tile whose cover has not landed, or has none,
// keeps the tinted glass above as its fallback, and takes the art when it arrives (SGRObserveImage). The tiles
// also stagger in once, the way Home's cards do; still under Reduce Motion.
//
// Under Reduce Transparency, or before iOS 26, the card is the color alone.
//
// Tree (trees/clean/search/01.txt:332-339): Control<Box> id=Components.UI.CategoryCardBrowse 177x108 >
// Encore.Box 177x108 clips > UIView r=4 clips (the Box's content view) > Encore.ImageView (the cover, turned 25 degrees
// at the trailing edge) and SPTEncoreLabel {8, 8} 120x18 (the title). The color is in no view: Box's layoutSubviews sets
// the path and the fill color of its animationLayer, a CAShapeLayer among its layer's sublayers, from the card's color
// set on every pass (Encore_LayoutKit.Box's fields, and -[Box layoutSubviews] calling setPath: and setFillColor:,
// 2026-09-17). So the color is read off that layer, and the layer is hidden rather than cleared, since Spotify fills it again.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

// The tint the glass takes of the card's color, and how dark the far corner of the color under it gets. Over
// cover art the tint drops to kArtTintAlpha, so the picture is the tile's color and the rim only catches it.
static const CGFloat kTintAlpha = 0.35;
static const CGFloat kArtTintAlpha = 0.12;
static const CGFloat kFarBrightness = 0.55;
// The scrim over the art: black this heavy behind the title, easing to the second at the trailing edge.
static const CGFloat kScrimLeading = 0.72;
static const CGFloat kScrimTrailing = 0.18;
// Where the title's top leading corner moves to, clear of the larger corner.
static const CGFloat kTitleInset = 12;
static const CGFloat kPressScale = 0.96;

static char kPartsKey, kRoundedKey;

@interface UIView (SGREncoreBox)
- (BOOL)isHighlighted;
@end

@interface SGRSearchCardPlate : UIView
@end

@implementation SGRSearchCardPlate
+ (Class)layerClass {
    return CAGradientLayer.class;
}
@end

@interface SGRSearchCardParts : NSObject
@property (nonatomic) SGRSearchCardPlate *plate;
@property (nonatomic) UIImageView *art;
@property (nonatomic) SGRSearchCardPlate *scrim;
@property (nonatomic) UIVisualEffectView *glass;
@property (nonatomic) UIColor *color;
@property (nonatomic) BOOL artOn;
@property (nonatomic) BOOL staggered;
@end

@implementation SGRSearchCardParts
@end

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign search: %@", what);
}

static BOOL isCategoryCard(UIView *box) {
    return [box.superview.accessibilityIdentifier isEqualToString:@"Components.UI.CategoryCardBrowse"];
}

// The Box's animationLayer: a shape layer no view owns.
static CAShapeLayer *fillLayerOf(UIView *box) {
    for (CALayer *layer in box.layer.sublayers) {
        if ([layer isKindOfClass:CAShapeLayer.class] && ![layer.delegate isKindOfClass:UIView.class]) return (CAShapeLayer *)layer;
    }
    return nil;
}

// Any other shape layer of the Box's that paints goes too: the glass is the card's only surface.
static void hideFills(UIView *box) {
    for (CALayer *layer in box.layer.sublayers) {
        if (![layer isKindOfClass:CAShapeLayer.class] || [layer.delegate isKindOfClass:UIView.class] || layer.hidden) continue;
        if (((CAShapeLayer *)layer).fillColor) layer.hidden = YES;
    }
}

// The Box's content view: its one subview of its own size that clips.
static UIView *contentOf(UIView *box) {
    for (UIView *sub in box.subviews) {
        if (sub.clipsToBounds && CGSizeEqualToSize(sub.bounds.size, box.bounds.size)) return sub;
    }
    return nil;
}

static void roundCorners(UIView *view, CGFloat radius) {
    CALayer *layer = view.layer;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
}

static UIColor *darker(UIColor *color) {
    CGFloat hue = 0, saturation = 0, brightness = 0, alpha = 1;
    if (![color getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) return color;
    return [UIColor colorWithHue:hue saturation:saturation brightness:brightness * kFarBrightness alpha:alpha];
}

static BOOL glassAllowed(void) {
    if (SGRReduceTransparency()) return NO;
    if (@available(iOS 26.0, *)) return YES;
    return NO;
}

static SGRSearchCardParts *partsIn(UIView *box, UIView *content) {
    SGRSearchCardParts *parts = objc_getAssociatedObject(box, &kPartsKey);
    if (!parts) {
        parts = [SGRSearchCardParts new];
        SGRSearchCardPlate *plate = [SGRSearchCardPlate new];
        plate.userInteractionEnabled = NO;
        plate.accessibilityElementsHidden = YES;
        plate.layer.zPosition = -3;
        CAGradientLayer *gradient = (CAGradientLayer *)plate.layer;
        gradient.startPoint = CGPointMake(0, 0);
        gradient.endPoint = CGPointMake(1, 1);
        parts.plate = plate;
        objc_setAssociatedObject(box, &kPartsKey, parts, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Behind the cover and the title whatever order Spotify keeps its own views in, by depth.
    if (parts.plate.superview != content) [content insertSubview:parts.plate atIndex:0];
    if (glassAllowed() && !parts.glass) {
        UIVisualEffectView *glass = [UIVisualEffectView new];
        // Dark like every glass of the redesign's, rather than by grace of the navigation stack Spotify
        // hosts the page in (Navbar/TabBar.x).
        glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        glass.userInteractionEnabled = NO;
        glass.accessibilityElementsHidden = YES;
        glass.layer.zPosition = -1;
        parts.glass = glass;
        parts.color = nil;
    }
    if (parts.glass && parts.glass.superview != content) [content insertSubview:parts.glass aboveSubview:parts.plate];
    if (parts.glass) parts.glass.hidden = !glassAllowed();
    return parts;
}

static void paint(SGRSearchCardParts *parts, UIColor *color, BOOL artOn) {
    if (parts.color && parts.artOn == artOn && CGColorEqualToColor(parts.color.CGColor, color.CGColor)) return;
    parts.color = color;
    parts.artOn = artOn;
    ((CAGradientLayer *)parts.plate.layer).colors = @[(id)color.CGColor, (id)darker(color).CGColor];
    if (@available(iOS 26.0, *)) {
        if (parts.glass) {
            UIGlassEffect *effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleClear];
            effect.tintColor = [color colorWithAlphaComponent:artOn ? kArtTintAlpha : kTintAlpha];
            parts.glass.effect = effect;
        }
    }
}

// The title's own position, before the move, is where Spotify's layout put its center.
static void moveTitleIn(UIView *content) {
    for (UIView *sub in content.subviews) {
        if (![NSStringFromClass(sub.class) containsString:@"EncoreLabel"]) continue;
        if (SGRSearchRedesignOn() && [sub isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)sub;
            UIFont *font = SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold,
                                   UIContentSizeCategoryExtraLarge);
            if (![label.font isEqual:font]) label.font = font;
            label.numberOfLines = 2;
            label.lineBreakMode = NSLineBreakByTruncatingTail;
        }
        CGPoint origin = CGPointMake(sub.center.x - sub.bounds.size.width / 2, sub.center.y - sub.bounds.size.height / 2);
        CGAffineTransform moved = CGAffineTransformMakeTranslation(MAX(0, kTitleInset - origin.x), MAX(0, kTitleInset - origin.y));
        if (!CGAffineTransformEqualToTransform(sub.transform, moved)) sub.transform = moved;
    }
}

static void roundCover(UIView *content) {
    for (UIView *sub in content.subviews) {
        if (![sub.accessibilityIdentifier isEqualToString:@"Encore.ImageView"]) continue;
        for (UIView *image in sub.subviews) {
            if (![image isKindOfClass:UIImageView.class]) continue;
            roundCorners(image, SGRRadiusThumbValue());
            if (!image.layer.masksToBounds) image.layer.masksToBounds = YES;
        }
    }
}

static void style(UIView *box);

// Spotify's cover on the tile: its holder and the picture inside it. A placeholder glyph is no cover: the
// picture has to be a bitmap of a cover's size before it can be the tile's background.
static UIImageView *coverIn(UIView *content, UIView **holder) {
    for (UIView *sub in content.subviews) {
        if (![sub.accessibilityIdentifier isEqualToString:@"Encore.ImageView"]) continue;
        for (UIView *image in sub.subviews) {
            if (![image isKindOfClass:UIImageView.class]) continue;
            if (holder) *holder = sub;
            return (UIImageView *)image;
        }
    }
    return nil;
}

static BOOL isArt(UIImage *image) {
    return image && image.CGImage && image.size.width >= 40 && image.size.height >= 40;
}

// The cover art across the tile, under the scrim and the glass, or the tinted glass alone while there is
// no art to show. Spotify's own turned cover goes by alpha while the art is up (alpha, not hidden: nothing
// here is Spotify's to rearrange, and the holder is not in a stack). Returns whether the art is showing.
static BOOL applyArt(UIView *box, UIView *content, SGRSearchCardParts *parts) {
    UIView *holder = nil;
    UIImageView *cover = coverIn(content, &holder);
    // The cover can land after the tile has laid out; the watch is replaced on every pass, so a cover
    // taken into another tile tells the tile it is in now (HomeTiles.m).
    if (cover) {
        __weak UIView *weakBox = box;
        SGRObserveImage(cover, ^(UIImageView *view) {
            UIView *strong = weakBox;
            if (strong && [view isDescendantOfView:strong]) style(strong);
        });
    }
    BOOL artOn = SGRSearchRedesignOn() && isArt(cover.image);
    if (!artOn) {
        if (parts.art) parts.art.hidden = YES;
        if (parts.scrim) parts.scrim.hidden = YES;
        if (holder && holder.alpha == 0) holder.alpha = 1;
        SGForEachView(content, ^(UIView *v) {
            if ([v isKindOfClass:UILabel.class]) ((UILabel *)v).shadowColor = nil;
        });
        return NO;
    }
    if (!parts.art) {
        UIImageView *art = [UIImageView new];
        art.contentMode = UIViewContentModeScaleAspectFill;
        art.clipsToBounds = YES;
        art.userInteractionEnabled = NO;
        art.accessibilityElementsHidden = YES;
        art.layer.zPosition = -2;
        parts.art = art;
        SGRSearchCardPlate *scrim = [SGRSearchCardPlate new];
        scrim.userInteractionEnabled = NO;
        scrim.accessibilityElementsHidden = YES;
        scrim.layer.zPosition = -1.5;
        CAGradientLayer *gradient = (CAGradientLayer *)scrim.layer;
        gradient.startPoint = CGPointMake(0, 0.5);
        gradient.endPoint = CGPointMake(1, 0.5);
        gradient.colors = @[(id)[UIColor colorWithWhite:0 alpha:kScrimLeading].CGColor,
                            (id)[UIColor colorWithWhite:0 alpha:kScrimTrailing].CGColor];
        parts.scrim = scrim;
    }
    if (parts.art.superview != content) [content insertSubview:parts.art aboveSubview:parts.plate];
    if (parts.scrim.superview != content) [content insertSubview:parts.scrim aboveSubview:parts.art];
    // The heavy end of the scrim stays behind the title, which leads.
    BOOL rtl = content.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CAGradientLayer *scrimGradient = (CAGradientLayer *)parts.scrim.layer;
    scrimGradient.startPoint = CGPointMake(rtl ? 1 : 0, 0.5);
    scrimGradient.endPoint = CGPointMake(rtl ? 0 : 1, 0.5);
    parts.art.hidden = NO;
    parts.scrim.hidden = NO;
    // The tile's art at the tile's size, not Spotify's turned thumbnail stretched across
    // it: the Kit fetches the largest copy (downsampled to the tile) or upscales off-main.
    if (!SGRArtworkUpgradedFor(parts.art, cover))
        SGRUpgradeArtwork(cover, parts.art, MAX(120, box.bounds.size.width));
    if (holder && holder.alpha != 0) holder.alpha = 0;
    // The title over a picture keeps a shadow, so a pale cover cannot wash it out past the scrim.
    SGForEachView(content, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        label.shadowColor = [UIColor colorWithWhite:0 alpha:0.6];
        label.shadowOffset = CGSizeMake(0, 1);
    });
    logOnce(@"category tiles on their cover art");
    return YES;
}

// The tiles stagger in once, across and down the first screenful, the way Home's cards do. A reused tile
// has had its turn; under Reduce Motion nothing moves.
static void staggerIn(UIView *box, SGRSearchCardParts *parts) {
    if (!SGRSearchRedesignOn() || parts.staggered || !box.window) return;
    CGRect inWindow = [box convertRect:box.bounds toView:nil];
    if (!CGRectIntersectsRect(inWindow, box.window.bounds)) return;
    parts.staggered = YES;
    if (SGRReduceMotion()) return;
    CGFloat delay = MIN(0.35, MAX(0, inWindow.origin.x) / 180.0 * 0.05 + MAX(0, inWindow.origin.y) / 240.0 * 0.04);
    box.alpha = 0;
    box.transform = CGAffineTransformMakeTranslation(0, 12);
    [UIView animateWithDuration:0.45 delay:delay usingSpringWithDamping:0.86 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         box.alpha = 1;
                         box.transform = CGAffineTransformIdentity;
                     } completion:nil];
}

static void style(UIView *box) {
    if (!isCategoryCard(box)) return;
    UIView *content = contentOf(box);
    CAShapeLayer *fill = fillLayerOf(box);
    if (!content || !fill) {
        logOnce([NSString stringWithFormat:@"a category card without its %@, left as Spotify's", content ? @"fill layer" : @"content view"]);
        return;
    }
    // A pressed card's fill is Spotify's pressed shade; the color is taken while it is not pressed.
    CGColorRef fillColor = fill.fillColor;
    SGRSearchCardParts *parts = partsIn(box, content);
    BOOL artOn = applyArt(box, content, parts);
    if (fillColor && CGColorGetAlpha(fillColor) > 0 && ![box isHighlighted]) {
        paint(parts, [UIColor colorWithCGColor:fillColor], artOn);
    } else if (parts.color && parts.artOn != artOn) {
        paint(parts, parts.color, artOn);
    }
    if (!parts.color) return;
    hideFills(box);

    // The card is cut at the card radius by the Box, which clips already and which Spotify gives no radius. Spotify puts
    // its own 4pt back on the content view between layout passes, and the color and the cover then showed past the glass
    // at the corners (on the phone, 2026-09-17); the content view keeps the card radius only for as long as it lasts.
    if (content.layer.cornerRadius != SGRRadiusCardValue() && objc_getAssociatedObject(box, &kRoundedKey)) {
        logOnce([NSString stringWithFormat:@"Spotify set a card's content radius back to %.0f; the Box's corner holds", content.layer.cornerRadius]);
    }
    objc_setAssociatedObject(box, &kRoundedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    roundCorners(box, SGRRadiusCardValue());
    if (!box.layer.masksToBounds) box.layer.masksToBounds = YES;
    roundCorners(content, SGRRadiusCardValue());
    CGRect bounds = content.bounds;
    if (!CGRectEqualToRect(parts.plate.frame, bounds)) parts.plate.frame = bounds;
    if (parts.art && !CGRectEqualToRect(parts.art.frame, bounds)) parts.art.frame = bounds;
    if (parts.scrim && !CGRectEqualToRect(parts.scrim.frame, bounds)) parts.scrim.frame = bounds;
    if (parts.glass && !CGRectEqualToRect(parts.glass.frame, bounds)) {
        parts.glass.frame = bounds;
        SGShapeGlass(parts.glass, SGRRadiusCardValue(), NO);
    }
    moveTitleIn(content);
    roundCover(content);
    staggerIn(box, parts);
    logOnce(parts.glass ? @"category cards on tinted glass" : @"category cards on their color, no glass");
}

%hook _TtCE16Encore_LayoutKitO16EncoreFoundation6Encore3Box
- (void)layoutSubviews {
    %orig;
    style((UIView *)self);
}

- (void)setHighlighted:(BOOL)highlighted {
    UIView *box = (UIView *)self;
    BOOL was = [box isHighlighted];
    %orig;
    if (was == highlighted || !isCategoryCard(box)) return;
    if (highlighted) SGRTapHaptic();
    SGRAnimate(SGRMotionPress, ^{
        box.transform = highlighted ? CGAffineTransformMakeScale(kPressScale, kPressScale) : CGAffineTransformIdentity;
    }, nil);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtCE16Encore_LayoutKitO16EncoreFoundation6Encore3Box"]);
}
