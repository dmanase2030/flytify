// Playlist redesign: the track rows on the field, the way the Music app has them -- no surface of their own,
// the track's cover at the leading edge with rounded corners (Dieu, 2026-12-15: the Favorite Songs layout,
// cover then title and artist, no number), the playing track's equalizer beside its title, and a
// hairline from the text's edge between one row and the next.
//
// Tree (trees/clean/playlist/02.txt:164-247): a cell id=Playlist.ItemCell holds an Encore.ListRow painted the
// base surface, and in it Encore.ImageView 48x48 (the artwork), Track.Row.Content.Title,
// Track.Row.Content.Subtitle and, at the trailing edge, Components.UI.ContextMenuButton. The row's own paint
// is cleared here rather than left to the Kit's repaint hook, which only hears about a color when Spotify
// sets it and not when a reused cell already carries one.
//
// Spotify's type and its spacing are left alone: the row is 64pt for a title of 18pt, and a larger font of
// the Kit's would be cut off by the box the element framework measured for it.
//
// The pills over the first row (own-playlist/01.txt:33) are a cell of the list: Add, Mix, Notes, Video,
// Edit, Sort and Name & details. The row is closed up -- ListUXPlatform_LayoutKit.ListLayout gives every
// item its height, so the cell can only close up where the layout asks it how tall it wants to be -- and
// Sort and Mix are put on the ⋯ sheet instead (PlaylistMenu.x), where the rest of the row already is. The
// cell is handed over as it lays out, so the sheet has Spotify's own buttons to fire.
//
// Not every cell of the list is a track row. Under the tracks Spotify puts the extender -- Recommended
// songs, its rows and Refresh (ListUXPlatformConsumers_PlaylistExtenderImpl) -- and its heading and its
// Refresh cell paint the base surface over the field, where the black made bands of them (device,
// trees/continuous/2.txt 2026-09-20). So the paint comes off every cell of the page, the Kit's way, and
// only the row below is a row.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Playlist.h"

// Under the text rather than the whole row, as the Music app draws it; the trailing end clears the page margin.
static const CGFloat kHairline = 0.5, kHairlineGap = 12;

static char kRowKey, kArtKey, kSubtitleKey, kLineKey, kToolbarKey, kDecorKey, kTitleKey;

static UIView *identified(UIView *root, NSString *identifier, const void *cacheKey) {
    return SGRFindByIdentifier(root, identifier, cacheKey);
}

static void clearSurface(UIView *view) {
    UIColor *color = view.backgroundColor;
    if (color && SGIsBaseSurface(color.CGColor)) view.backgroundColor = UIColor.clearColor;
}

static void applyHairline(UIView *row, CGFloat leading) {
    CALayer *line = objc_getAssociatedObject(row, &kLineKey);
    if (!line) {
        line = [CALayer layer];
        line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        line.zPosition = 1;
        objc_setAssociatedObject(row, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != row.layer) [row.layer addSublayer:line];
    CGRect bounds = row.bounds;
    CGRect frame = CGRectMake(leading, bounds.size.height - kHairline,
                              MAX(0, bounds.size.width - leading - SGRSideMargin), kHairline);
    if (CGRectEqualToRect(line.frame, frame)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    line.frame = frame;
    [CATransaction commit];
}

static void applyRow(UIView *cell) {
    clearSurface(cell);
    UIView *row = identified(cell, @"Encore.ListRow", &kRowKey);
    if (!row) return;
    clearSurface(row);

    CGFloat leading = SGRSideMargin + 48 + kHairlineGap;
    UIView *art = identified(row, @"Encore.ImageView", &kArtKey);
    if (art) {
        if (art.layer.cornerRadius != SGRRadiusThumbValue()) {
            art.layer.cornerRadius = SGRRadiusThumbValue();
            art.layer.cornerCurve = kCACornerCurveContinuous;
            art.clipsToBounds = YES;
        }
        CGRect frame = [row convertRect:art.bounds fromView:art];
        if (frame.size.width > 0) leading = CGRectGetMaxX(frame) + kHairlineGap;
    }

    UIView *subtitle = identified(row, @"Track.Row.Content.Subtitle", &kSubtitleKey);
    SGForEachView(subtitle, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (![label.textColor isEqual:SGRSecondary()]) label.textColor = SGRSecondary();
    });

    // The cover stays, at the cover-size setting's scale; the playing track's equalizer
    // are beside its title, and its title takes the accent.
    if (art) {
        if (art.alpha != 1) art.alpha = 1;
        SGRApplyRowCoverSize(art);
        NSInteger number = 0;
        for (UIView *v = cell.superview; v && !number; v = v.superview) {
            if ([v isKindOfClass:UICollectionView.class]) {
                NSIndexPath *path = [(UICollectionView *)v indexPathForCell:(UICollectionViewCell *)cell];
                number = path ? path.item + 1 : 0;
            }
        }
        UIView *titleBox = identified(row, @"Track.Row.Content.Title", &kTitleKey);
        __block UILabel *title = nil, *artist = nil;
        SGForEachView(titleBox, ^(UIView *v) {
            if (!title && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) title = (UILabel *)v;
        });
        SGForEachView(subtitle, ^(UIView *v) {
            if (!artist && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) artist = (UILabel *)v;
        });
        if (number > 0) {
            BOOL paused = NO;
            BOOL playing = SGRRowIsPlaying(title.text, artist.text, &paused);
            CGRect frame = [row convertRect:art.bounds fromView:art];
            SGRDecorateTrackRow(cell, &kDecorKey, row, frame, 0, playing, paused, title,
                                number <= 12 ? number - 1 : -1);
        }
    }
    applyHairline(row, leading);
}

// The curation chips (Add / Video / Edit / Sort) as iOS glass (Dieu, 2026-12-29):
// Spotify paints them opaque; clear that paint and put a real glass capsule behind
// each chip's label. Few chips, so real glass is affordable here. Defensive: a chip
// is only touched when its label matches and its container is pill-sized.
static char kChipGlassKey;
static void glassifyChips(UIView *cell) {
    static NSSet *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = [NSSet setWithArray:@[@"Add", @"Video", @"Edit", @"Sort", @"Mix", @"Notes"]]; });
    SGForEachView(cell, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        if (![names containsObject:((UILabel *)v).text ?: @""]) return;
        UIView *chip = v.superview;
        while (chip && chip != cell && (chip.bounds.size.height < 28 || chip.bounds.size.height > 56
               || chip.bounds.size.width < 44)) chip = chip.superview;
        if (!chip || chip == cell) return;
        if (chip.backgroundColor && chip.backgroundColor != UIColor.clearColor)
            chip.backgroundColor = UIColor.clearColor;
        chip.layer.cornerRadius = chip.bounds.size.height / 2;
        chip.clipsToBounds = YES;
        SGRGlassCapsuleInside(chip, &kChipGlassKey, chip.bounds.size, NO);
    });
}

%hook _TtC35ListUXPlatform_FreeTierPlaylistImpl25ElementCollectionViewCell
- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    if (highlighted) SGRTapHaptic();
    if (SGRReduceMotion()) return;
    SGRAnimate(SGRMotionPress, ^{
        ((UIView *)self).transform = highlighted ? CGAffineTransformMakeScale(0.98, 0.98)
                                                 : CGAffineTransformIdentity;
    }, nil);
}

- (void)prepareForReuse {
    SGRRowDecorRestore((UIView *)self, &kDecorKey);
    UIView *art = identified((UIView *)self, @"Encore.ImageView", &kArtKey);
    if (art.alpha == 0) art.alpha = 1;
    %orig;
}

- (void)layoutSubviews {
    SGRRowDecorRestore((UIView *)self, &kDecorKey);
    %orig;
    UIView *cell = (UIView *)self;
    if (!SGRPlaylistHeaderOf(cell)) return;
    SGRClearCellPaint(cell);
    SGRPlaylistTakeCuration(cell);
    glassifyChips(cell);
    applyRow(cell);
}

- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes *)attributes {
    UICollectionViewLayoutAttributes *result = %orig;
    if (!SGRFindByIdentifier((UIView *)self, SGRPlaylistCurationIdentifier, &kToolbarKey)) return result;
    result.size = CGSizeMake(result.size.width, 0);
    ((UIView *)self).clipsToBounds = YES;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign playlist: curation pills asked for a height, answered 0"); });
    return result;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC35ListUXPlatform_FreeTierPlaylistImpl25ElementCollectionViewCell"]);
}
