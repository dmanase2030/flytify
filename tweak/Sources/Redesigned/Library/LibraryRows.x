// Library redesign: the rows of Your Library and of a folder inside it, and the cards of its grid.
//
// Tree (trees/clean/library/03.txt:30-73, 06.txt:28-40): every cell of the list is a
// YourLibrarySwipeableCollectionViewCellContainer holding either a 402x80 row -- id=Playlist.Row.Library,
// Album.Row.Library or Podcast.Row.Library, all three an AutoLayoutStackView {16, 8} 370x64 of
// id=Artwork.Row.Library 64x64 r=4 and, 12pt after it, the title over its kind and its owner -- or a
// 112.67x161.33 card, id=Components.UI.CardLibrary, over id=Components.UI.CardLibrary.Artwork r=4.
//
// The artwork takes the Kit's radius for its size with continuous corners, Spotify's 4pt being the square
// corner of its own look; an artist's picture already carries a radius half its side and is left the circle
// it is (r=32 in the trees, 2 of the 90 rows recorded). And a hairline runs between the rows from the text's
// leading edge, which is where a library list draws one -- a layer rather than a view, since the rows are
// reused as fast as the list scrolls, with its actions off so a reused row does not slide its line into place.
//
// While the Library redesign switch is on, the layout is the toggle's (LibraryGrid.x), and a cell can find
// itself in the other shape from the one Spotify built it for: a row's cell in a grid column, or a card's
// cell across a list row. Those are drawn the other way by an overlay of the redesign's own -- the cover
// copied big with the title and its kind under it, or the cover small with them beside it -- the way Home's
// large cards are drawn (Redesigned/Home/HomeTopPicks.x). Spotify's row or card goes transparent under it
// (alpha, never hidden: what Spotify arranges traps its stack when it hides, Kit/SGRRestyle.h), and only
// that root: a swipe's own views are another root and keep their alpha, so a swipe still shows what it
// always showed. The overlay takes no touches and is hidden from accessibility, so the tap, the swipe, the
// long press and what VoiceOver reads are Spotify's cell's own. What the overlay does not carry over is
// whatever else the row drew -- a pin, an explicit badge, a download mark; the title and its kind are the
// two labels it copies. A cover that has not landed yet is a symbol on an elevated fill, and takes the
// picture when it arrives (SGRObserveImage). The first screenful of cards staggers in once, still under
// Reduce Motion; a cell reused after that is simply there.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Library.h"

// What a row leaves between its artwork and its text (03.txt:36 and :39: the artwork ends at 64, the text
// starts at 76), and where the hairline starts with it.
static const CGFloat kTextGap = 12;

static char kThumbKey, kCoverKey, kLineKey, kPartsKey;

typedef NS_ENUM(NSInteger, SGRLibraryCellMode) {
    SGRLibraryCellModeNone,   // Spotify's own shape in Spotify's own frame: no overlay
    SGRLibraryCellModeCard,   // a row's cell in a grid column, drawn as a card
    SGRLibraryCellModeRow,    // a card's cell across a list row, drawn as a row
};

@interface SGRLibraryCellParts : NSObject
@property (nonatomic, strong) UIView *overlay;
@property (nonatomic, strong) UIImageView *cover;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *subtitle;
@property (nonatomic, strong) NSArray<UIView *> *hiddenRoots;   // Spotify's roots, transparent under the overlay
@property (nonatomic) SGRLibraryCellMode mode;
@property (nonatomic) BOOL staggered;
@property (nonatomic) BOOL likedTile;
@end
@implementation SGRLibraryCellParts
@end

// Spotify gives a cover a square corner and an artist's picture a circle. Only the square becomes the Kit's.
static void roundCorners(UIView *artwork, CGFloat radius) {
    if (!artwork) return;
    CGFloat side = MIN(artwork.bounds.size.width, artwork.bounds.size.height);
    CALayer *layer = artwork.layer;
    if (side < 1 || layer.cornerRadius >= side / 2 - 0.5) return;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    if (!layer.masksToBounds) layer.masksToBounds = YES;
}

static BOOL isCircular(UIView *artwork) {
    CGFloat side = MIN(artwork.bounds.size.width, artwork.bounds.size.height);
    return side > 1 && artwork.layer.cornerRadius >= side / 2 - 0.5;
}

// The line under a row, from its text's leading edge to the trailing edge of the page. A cell holding a card
// has none, and one reused from a row into a card loses the line it was left with.
static void hairline(UIView *cell, UIView *thumb) {
    CALayer *line = objc_getAssociatedObject(cell, &kLineKey);
    CGSize size = cell.bounds.size;
    CGRect artwork = thumb ? SGFrameIn(thumb, cell) : CGRectZero;
    BOOL wanted = thumb && size.width > 300 && size.height <= 120 && artwork.size.width > 1;
    if (!wanted) {
        if (line && !line.hidden) line.hidden = YES;
        return;
    }
    if (!line) {
        line = [CALayer layer];
        line.backgroundColor = SGRHairline().CGColor;
        objc_setAssociatedObject(cell, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != cell.layer) [cell.layer addSublayer:line];

    CGFloat thickness = 1.0 / MAX(1, cell.window.screen.scale ?: UIScreen.mainScreen.scale);
    CGFloat leading = CGRectGetMaxX(artwork) + kTextGap;
    CGRect frame = CGRectMake(leading, size.height - thickness, MAX(0, size.width - leading), thickness);
    if (line.hidden || !CGRectEqualToRect(line.frame, frame)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        line.hidden = NO;
        line.frame = frame;
        [CATransaction commit];
    }
}

#pragma mark - the overlay

static SGRLibraryCellParts *partsIn(UIView *cell) {
    SGRLibraryCellParts *parts = objc_getAssociatedObject(cell, &kPartsKey);
    if (!parts) {
        parts = [SGRLibraryCellParts new];
        parts.overlay = [UIView new];
        parts.overlay.userInteractionEnabled = NO;
        parts.overlay.accessibilityElementsHidden = YES;
        parts.cover = [UIImageView new];
        parts.cover.contentMode = UIViewContentModeScaleAspectFill;
        parts.cover.clipsToBounds = YES;
        parts.cover.backgroundColor = SGRElevated(UIColor.blackColor);
        parts.cover.tintColor = SGRTertiary();
        [parts.overlay addSubview:parts.cover];
        parts.title = [UILabel new];
        parts.title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
        parts.title.textColor = SGRPrimary();
        parts.title.lineBreakMode = NSLineBreakByTruncatingTail;
        [parts.overlay addSubview:parts.title];
        parts.subtitle = [UILabel new];
        parts.subtitle.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
        parts.subtitle.textColor = SGRSecondary();
        parts.subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
        [parts.overlay addSubview:parts.subtitle];
        objc_setAssociatedObject(cell, &kPartsKey, parts, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return parts;
}

static void restore(UIView *cell, SGRLibraryCellParts *parts) {
    for (UIView *root in parts.hiddenRoots) if (root.alpha == 0) root.alpha = 1;
    parts.hiddenRoots = nil;
    parts.mode = SGRLibraryCellModeNone;
    [parts.overlay removeFromSuperview];
    parts.overlay.alpha = 1;
    parts.overlay.transform = CGAffineTransformIdentity;
}

// The picture inside an artwork holder, or the holder itself where it is one.
static UIImageView *imageIn(UIView *artwork) {
    if ([artwork isKindOfClass:UIImageView.class]) return (UIImageView *)artwork;
    __block UIImageView *found = nil;
    SGForEachView(artwork, ^(UIView *view) {
        if (!found && [view isKindOfClass:UIImageView.class]) found = (UIImageView *)view;
    });
    return found;
}

// Spotify's labels with text, top to bottom then leading to trailing: the title, then its kind and owner.
static NSArray<UILabel *> *labelsIn(UIView *cell, SGRLibraryCellParts *parts) {
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SGForEachView(cell, ^(UIView *view) {
        if (![view isKindOfClass:UILabel.class] || view == parts.title || view == parts.subtitle) return;
        if (((UILabel *)view).text.length && SGShownUnder(view, cell)) [labels addObject:(UILabel *)view];
    });
    return [labels sortedArrayUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGRect fa = SGFrameIn(a, cell), fb = SGFrameIn(b, cell);
        if (fabs(fa.origin.y - fb.origin.y) > 4) return fa.origin.y < fb.origin.y ? NSOrderedAscending : NSOrderedDescending;
        return fa.origin.x < fb.origin.x ? NSOrderedAscending : fa.origin.x > fb.origin.x ? NSOrderedDescending : NSOrderedSame;
    }];
}

// The root Spotify built the row or card as: the artwork's ancestor that the cell itself holds. A swipe's
// views are held apart from it and are not touched.
static UIView *rootOf(UIView *artwork, UIView *cell) {
    UIView *root = artwork;
    while (root && root.superview && root.superview != cell) root = root.superview;
    return root && root.superview == cell ? root : nil;
}

// The cover at the size the card draws it: a row's 64pt thumbnail stretched over a grid
// card was the blur Dieu saw, so the Kit fetches the largest copy Spotify serves for the
// picture (or upscales where nothing names it) instead of copying the thumbnail up.
static void setCover(SGRLibraryCellParts *parts, UIImageView *source, BOOL circular, CGFloat points) {
    if (parts.likedTile && points > 100) return;   // the flat heart tile stands
    SGRApplyCoverStyle(parts.cover, points > 100 ? (SGRLibraryAppleStyleOn() ? 10 : 16) * SGRRadiusScale() : SGRRadiusThumbValue());
    UIImage *image = source.image;
    if (image) {
        parts.cover.contentMode = UIViewContentModeScaleAspectFill;
        if (!SGRArtworkUpgradedFor(parts.cover, source)) SGRUpgradeArtwork(source, parts.cover, points);
    } else {
        UIImage *symbol = [UIImage systemImageNamed:circular ? @"person.fill" : @"music.note"
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28
                                                                                                    weight:UIImageSymbolWeightRegular]];
        if (parts.cover.image != symbol) parts.cover.image = symbol;
        parts.cover.contentMode = UIViewContentModeCenter;
    }
}

// The first screenful of cards staggers in, left to right and down; past it, and under Reduce Motion,
// a card is simply there. Once per cell: a reused cell has already had its entrance.
static void stagger(UIView *cell, SGRLibraryCellParts *parts) {
    if (parts.staggered) return;
    parts.staggered = YES;
    if (SGRReduceMotion() || !cell.window) return;
    UIView *list = cell.superview;
    while (list && ![list isKindOfClass:UICollectionView.class]) list = list.superview;
    if (list) {
        CGRect frame = [cell convertRect:cell.bounds toView:list];
        CGFloat top = frame.origin.y - ((UICollectionView *)list).contentOffset.y;
        if (top > list.bounds.size.height * 1.5) return;
    }
    NSInteger item = -1;
    if (list && [cell isKindOfClass:UICollectionViewCell.class]) {
        NSIndexPath *path = [(UICollectionView *)list indexPathForCell:(UICollectionViewCell *)cell];
        if (path) item = path.item;
    }
    NSTimeInterval delay = item >= 0 ? MIN(item, 8) * 0.04 : 0;
    parts.overlay.alpha = 0;
    parts.overlay.transform = CGAffineTransformMakeTranslation(0, 10);
    __weak UIView *weakOverlay = parts.overlay;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *overlay = weakOverlay;
        if (!overlay || !overlay.superview) return;
        SGRAnimate(SGRMotionLayout, ^{
            overlay.alpha = 1;
            overlay.transform = CGAffineTransformIdentity;
        }, nil);
    });
}

static void overlay(UIView *cell, SGRLibraryCellParts *parts, SGRLibraryCellMode mode, UIView *artwork) {
    NSArray<UILabel *> *labels = labelsIn(cell, parts);
    if (!labels.count) {
        restore(cell, parts);
        return;
    }
    // Every root carrying the artwork or a copied label goes transparent, not
    // just the artwork's: where Spotify splits a card's cover and its text
    // across sibling roots, hiding one left the other's Liked Songs / Your
    // Episodes title standing under the overlay's copy, doubled.
    NSMutableArray<UIView *> *roots = [NSMutableArray array];
    UIView *artworkRoot = rootOf(artwork, cell);
    if (artworkRoot) [roots addObject:artworkRoot];
    for (UILabel *label in labels) {
        UIView *labelRoot = rootOf(label, cell);
        if (labelRoot && ![roots containsObject:labelRoot]) [roots addObject:labelRoot];
    }
    for (UIView *old in parts.hiddenRoots)
        if (![roots containsObject:old] && old.alpha == 0) old.alpha = 1;
    parts.hiddenRoots = roots;
    for (UIView *root in roots) if (root.alpha != 0) root.alpha = 0;
    if (parts.mode != mode) {
        // A grid/list switch redraws in place: no entrance fade, no leftover
        // transform, so the old shape never ghosts under the new one.
        parts.staggered = YES;
        parts.overlay.alpha = 1;
        parts.overlay.transform = CGAffineTransformIdentity;
    }
    parts.mode = mode;
    if (parts.overlay.superview != cell) [cell addSubview:parts.overlay];
    if (cell.subviews.lastObject != parts.overlay) [cell bringSubviewToFront:parts.overlay];
    parts.overlay.frame = cell.bounds;

    CGSize size = cell.bounds.size;
    BOOL circular = isCircular(artwork);
    UIImageView *source = imageIn(artwork);
    parts.likedTile = mode == SGRLibraryCellModeCard &&
        [labels.firstObject.text isEqualToString:@"Liked Songs"];
    CGFloat coverPoints = mode == SGRLibraryCellModeCard
        ? (circular ? floor(size.width * 0.72) : size.width)
        : round(64 * SGRRowCoverScale());
    setCover(parts, source, circular, coverPoints);
    if (source) {
        __weak SGRLibraryCellParts *weakParts = parts;
        SGRObserveImage(source, ^(UIImageView *view) {
            if (weakParts && weakParts.mode != SGRLibraryCellModeNone)
                setCover(weakParts, view, circular, MAX(coverPoints, weakParts.cover.bounds.size.width));
        });
    }
    NSString *title = labels.firstObject.text;
    if (![parts.title.text isEqualToString:title]) parts.title.text = title;
    NSString *subtitle = labels.count > 1 ? labels[1].text : nil;
    // Less text on a card: "Album - The Marias" reads as just the artist. Only a short
    // kind word before a separator is dropped; anything else stands as Spotify wrote it.
    if (mode == SGRLibraryCellModeCard && subtitle.length) {
        for (NSString *sep in @[@" \u00b7 ", @" \u2022 ", @" - "]) {
            NSRange cut = [subtitle rangeOfString:sep];
            if (cut.location != NSNotFound && cut.location > 0 && cut.location <= 16) {
                subtitle = [subtitle substringFromIndex:cut.location + cut.length];
                break;
            }
        }
    }
    // Liked Songs as a flat dark-accent tile with a big heart, the mockup's first card.
    // Exact title only; a reused cell re-runs this and setCover has already restored art.
    if (parts.likedTile) {
        SGRApplyCoverStyle(parts.cover, (SGRLibraryAppleStyleOn() ? 10 : 16) * SGRRadiusScale());
        parts.cover.image = [UIImage systemImageNamed:@"heart.fill"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:52
                                                                             weight:UIImageSymbolWeightSemibold]];
        parts.cover.contentMode = UIViewContentModeCenter;
        parts.cover.tintColor = SGRAccent();
        parts.cover.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.28];
    } else if (parts.cover.backgroundColor != SGRElevated(UIColor.blackColor)) {
        parts.cover.backgroundColor = SGRElevated(UIColor.blackColor);
    }
    if (![parts.subtitle.text isEqualToString:subtitle]) parts.subtitle.text = subtitle;
    parts.subtitle.hidden = !subtitle.length;

    CGFloat titleHeight = ceil(parts.title.font.lineHeight);
    if (mode == SGRLibraryCellModeCard && SGRLibraryAppleStyleOn()) {
        parts.title.numberOfLines = 2;
        CGFloat room = size.height - (circular ? floor(size.width * 0.72) : size.width) - 9
            - (subtitle.length ? ceil(parts.subtitle.font.lineHeight) + 2 : 0);
        CGSize fit = [parts.title sizeThatFits:CGSizeMake(size.width, titleHeight * 2)];
        titleHeight = MAX(titleHeight, MIN(ceil(fit.height), MAX(titleHeight, room)));
    } else {
        parts.title.numberOfLines = 1;
    }
    CGFloat subtitleHeight = subtitle.length ? ceil(parts.subtitle.font.lineHeight) : 0;
    if (mode == SGRLibraryCellModeCard) {
        CGFloat coverSide = circular ? floor(size.width * 0.72) : size.width;
        parts.cover.frame = CGRectMake((size.width - coverSide) / 2, 0, coverSide, coverSide);
        if (circular) parts.cover.layer.cornerRadius = coverSide / 2;
        parts.cover.layer.cornerCurve = kCACornerCurveContinuous;
        CGFloat textTop = coverSide + 9;
        parts.title.frame = CGRectMake(0, textTop, size.width, titleHeight);
        parts.subtitle.frame = CGRectMake(0, textTop + titleHeight + 2, size.width, subtitleHeight);
        stagger(cell, parts);
    } else {
        CGFloat thumb = round(64 * SGRRowCoverScale());
        parts.cover.frame = CGRectMake(SGRSideMargin, (size.height - thumb) / 2, thumb, thumb);
        if (circular) parts.cover.layer.cornerRadius = thumb / 2;
        parts.cover.layer.cornerCurve = kCACornerCurveContinuous;
        CGFloat textX = SGRSideMargin + thumb + kTextGap;
        CGFloat textTop = (size.height - titleHeight - subtitleHeight) / 2;
        parts.title.frame = CGRectMake(textX, textTop, MAX(0, size.width - textX - SGRSideMargin), titleHeight);
        parts.subtitle.frame = CGRectMake(textX, textTop + titleHeight,
                                          MAX(0, size.width - textX - SGRSideMargin), subtitleHeight);
    }
}

static void style(UIView *cell) {
    UIView *thumb = SGRFindByIdentifier(cell, @"Artwork.Row.Library", &kThumbKey);
    UIView *cardArtwork = thumb ? nil : SGRFindByIdentifier(cell, @"Components.UI.CardLibrary.Artwork", &kCoverKey);
    if (thumb) {
        roundCorners(thumb, SGRRadiusThumbValue());
        SGRApplyRowCoverSize(thumb);
        UIImageView *thumbImage = imageIn(thumb);
        if (thumbImage) SGRUpgradeArtworkInPlace(thumbImage);
        SGRApplyCoverStyle(thumb, SGRRadiusThumbValue());
    }
    // A card's cover at the player's radius while the redesign draws the grid, the cover radius before it.
    else if (cardArtwork) {
        roundCorners(cardArtwork, SGRLibraryRedesignOn() ? SGRRadiusArtworkValue() : SGRRadiusCoverValue());
        UIImageView *cardImage = imageIn(cardArtwork);
        if (cardImage) SGRUpgradeArtworkInPlace(cardImage);
        SGRApplyCoverStyle(cardArtwork, SGRRadiusArtworkValue());
    }

    SGRLibraryCellParts *parts = objc_getAssociatedObject(cell, &kPartsKey);
    CGSize size = cell.bounds.size;
    SGRLibraryCellMode mode = SGRLibraryCellModeNone;
    if (SGRLibraryRedesignOn() && size.width > 1 && size.height > 1) {
        // A card's cell in the grid is drawn by the overlay too: left to Spotify in a
        // column wider than its own, its artwork stretched under the header and the
        // first row (Liked Songs, Your Episodes) showed titles with no cover over them.
        if ((thumb || cardArtwork) && size.width < 300 && size.height > 120) mode = SGRLibraryCellModeCard;
        else if (cardArtwork && size.width >= 300 && size.height <= 120) mode = SGRLibraryCellModeRow;
    }
    if (mode == SGRLibraryCellModeNone) {
        if (parts) restore(cell, parts);
        hairline(cell, thumb);
    } else {
        if (!parts) parts = partsIn(cell);
        overlay(cell, parts, mode, thumb ?: cardArtwork);
        hairline(cell, mode == SGRLibraryCellModeRow ? parts.cover : nil);
    }

    // The first cell that held an artwork, so the line says what was found rather than what had not loaded yet.
    static BOOL logged;
    if (!logged && thumb && thumb.bounds.size.width > 1) {
        logged = YES;
        SGLog(@"redesign library: rows styled, first cell %@, thumbnail %@ at r=%.1f, mode %ld",
              NSStringFromCGSize(cell.bounds.size), NSStringFromCGSize(thumb.bounds.size), thumb.layer.cornerRadius,
              (long)mode);
    }
}

%hook _TtC21YourLibrary_CommonKit47YourLibrarySwipeableCollectionViewCellContainer
- (void)prepareForReuse {
    %orig;
    // A reused cell starts as Spotify's again: the overlay (with the last
    // item's title on it) and the hairline come off until layout redraws.
    SGRLibraryCellParts *parts = objc_getAssociatedObject((UIView *)self, &kPartsKey);
    if (parts) restore((UIView *)self, parts);
    CALayer *line = objc_getAssociatedObject((UIView *)self, &kLineKey);
    if (line && !line.hidden) line.hidden = YES;
}
- (void)layoutSubviews {
    %orig;
    style((UIView *)self);
}
- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    if (highlighted && SGRLibraryRedesignOn()) SGRTapHaptic();
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC21YourLibrary_CommonKit47YourLibrarySwipeableCollectionViewCellContainer"]);
}
