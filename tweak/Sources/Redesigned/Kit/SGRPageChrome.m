// The sticky mini header and the track row decor (SGRPageChrome.h).
#import "Core/SGCore.h"
#import "SGRPageChrome.h"
#import "SGRActionRow.h"
#import "SGRGlass.h"
#import "SGRTokens.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGLastTrack.h"

BOOL SGRFullBleedHeaderOn(void) {
    static NSInteger on = -1;
    if (on < 0) on = SGEnabled(SGRKeyFullBleedHeader);
    return on;
}

#pragma mark - the sticky mini header

// Under the corner buttons (back and the pinned ⋯, 44pt at the safe area's top), inset like the
// rows, a glass capsule the height of the action row.
static const CGFloat kStickyHeight = 52, kStickyInset = 16, kStickyGap = 8, kStickyCover = 36;

@interface SGRStickyHeader : UIView
// Strong: KVO does not retain its observer, and the observed scroll view must not
// dealloc with this still registered on it. No cycle: the scroll view does not
// retain the sticky header, which the page holds.
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic) CGFloat reveal;
@property (nonatomic) BOOL wanted;   // a title and a play control to show, once scrolled to it
@property (nonatomic, weak) UIView *fadeView;   // the big header's title block, faded out as this fades in
- (void)showTitle:(NSString *)title cover:(UIImage *)cover play:(UIView *)play;
- (void)placeInPage:(UIView *)page;
@end

@implementation SGRStickyHeader {
    UIImageView *_cover;
    UILabel *_title;
    SGRPlayCapsule *_play;
    BOOL _watching;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.alpha = 0;
    self.userInteractionEnabled = NO;
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = SGRRadiusThumbValue();
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_cover];
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _title.textColor = SGRPrimary();
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_title];
    _play = [[SGRPlayCapsule alloc] initWithFrame:CGRectZero];
    _play.fillColor = UIColor.whiteColor;
    [self addSubview:_play];
    return self;
}

- (void)showTitle:(NSString *)title cover:(UIImage *)cover play:(UIView *)play {
    if (![_title.text isEqualToString:title]) {
        _title.text = title;
        [self setNeedsLayout];
    }
    if (cover && _cover.image != cover) {
        // The cover arriving or changing crossfades, as the hero's does.
        [UIView transitionWithView:_cover duration:SGRCrossfade
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ self->_cover.image = cover; } completion:nil];
    }
    if (play) {
        _play.contentColor = UIColor.blackColor;
        [_play feedFrom:play];
    }
    _play.hidden = play == nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!isfinite(self.bounds.size.width) || !isfinite(self.bounds.size.height)) return;
    static char kGlassKey;
    SGRGlassCapsuleInside(self, &kGlassKey, self.bounds.size, NO);
    CGFloat height = self.bounds.size.height;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat playWidth = _play.hidden ? 0 : MIN(MAX(104, [_play sgr_width]), self.bounds.size.width * 0.42);
    if (!isfinite(playWidth)) playWidth = 0;
    CGFloat coverScale = SGRRowCoverScale();
    CGFloat coverSide = isfinite(coverScale) ? round(kStickyCover * coverScale) : kStickyCover;
    coverSide = MIN(MAX(0, height - 8), MAX(0, coverSide));
    _cover.layer.cornerRadius = SGRRadiusThumbValue();
    CGFloat coverX = rtl ? self.bounds.size.width - 8 - coverSide : 8;
    _cover.frame = CGRectMake(coverX, (height - coverSide) / 2, coverSide, coverSide);
    CGFloat playX = rtl ? 8 : self.bounds.size.width - 8 - playWidth;
    _play.frame = CGRectMake(playX, (height - SGRActionHeight + 8) / 2, playWidth, SGRActionHeight - 8);
    CGFloat textX = rtl ? 8 + playWidth + 10 : 8 + coverSide + 10;
    CGFloat textWidth = MAX(0, self.bounds.size.width - textX - (rtl ? 8 + coverSide + 10 : 8 + playWidth + 10));
    [_title sizeToFit];
    _title.frame = CGRectMake(textX, (height - _title.bounds.size.height) / 2, textWidth, _title.bounds.size.height);
}

- (void)placeInPage:(UIView *)page {
    UIWindow *window = page.window;
    CGFloat top = window ? window.safeAreaInsets.top : page.safeAreaInsets.top;
    if (window) top = [page convertPoint:CGPointMake(0, top) fromView:nil].y;
    if (!isfinite(top)) top = 0;
    CGFloat pageWidth = isfinite(page.bounds.size.width) ? page.bounds.size.width : 0;
    CGRect frame = CGRectMake(kStickyInset, top + SGRGlassCircleSize + kStickyGap,
                              MAX(0, pageWidth - 2 * kStickyInset), kStickyHeight);
    if (!CGRectEqualToRect(self.frame, frame)) self.frame = frame;
    [self sgr_updateVisibility];
}

// Hidden at rest, and fades and rises in over the 48pt after the big header has scrolled
// away -- not before it: fading in ahead of the reveal point, with a reveal measured
// small on a short header, left the pill sitting over the hero from the first load
// (device, 2026-12-15). Under Reduce Motion it only fades. The pill takes touches only
// while it is showing, so it never eats a tap meant for a row.
- (void)sgr_updateVisibility {
    CGFloat offset = self.scroll ? self.scroll.contentOffset.y + self.scroll.adjustedContentInset.top : 0;
    if (!isfinite(offset)) offset = 0;
    CGFloat reveal = isfinite(self.reveal) ? MAX(self.reveal, 160) : 160;
    CGFloat shown = self.wanted && self.scroll ? MIN(1, MAX(0, (offset - reveal) / 48)) : 0;
    if (!isfinite(shown)) shown = 0;
    if (fabs(self.alpha - shown) > 0.01) self.alpha = shown;
    self.hidden = shown <= 0.01;
    self.userInteractionEnabled = shown > 0.6;
    // The big header's title and Play go as the sticky's come: one title, one Pause.
    if (self.fadeView && fabs(self.fadeView.alpha - (1 - shown)) > 0.01)
        self.fadeView.alpha = 1 - shown;
    CGFloat rise = SGRReduceMotion() ? 0 : (1 - shown) * 10;
    CGAffineTransform transform = CGAffineTransformMakeTranslation(0, -rise);
    if (!CGAffineTransformEqualToTransform(self.transform, transform)) self.transform = transform;
}

- (void)setScroll:(UIScrollView *)scroll {
    if (_scroll == scroll) return;
    if (_watching) [_scroll removeObserver:self forKeyPath:@"contentOffset"];
    _scroll = scroll;
    _watching = scroll != nil;
    if (scroll) [scroll addObserver:self forKeyPath:@"contentOffset" options:0 context:NULL];
    [self sgr_updateVisibility];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (object != _scroll || ![keyPath isEqualToString:@"contentOffset"]) return;
    SGBreadcrumbThrottled(@"scroll.stickyHeader", 2);
    [self sgr_updateVisibility];
}

- (void)dealloc {
    // _scroll is strong, so it is still alive here to take the observer off.
    if (_watching && _scroll) [_scroll removeObserver:self forKeyPath:@"contentOffset"];
    _watching = NO;
}

@end

@interface SGRPageScrollBox : NSObject
@property (nonatomic, weak) UIScrollView *value;
@end
@implementation SGRPageScrollBox
@end

static char kPageScrollKey;
UIScrollView *SGRPageScrollView(UIView *page) {
    // Cached weakly on the page (a retained box holding a weak ref, never an ASSIGN
    // association, which would dangle when Spotify swaps the list): callers ask from
    // header layoutSubviews, i.e. per collapse step while scrolling, and the walk
    // below is the whole page tree.
    SGRPageScrollBox *box = objc_getAssociatedObject(page, &kPageScrollKey);
    UIScrollView *cached = box.value;
    if (cached && [cached isDescendantOfView:page]) return cached;
    __block UIScrollView *largest = nil;
    SGForEachView(page, ^(UIView *v) {
        if (![v isKindOfClass:UIScrollView.class]) return;
        UIScrollView *scroll = (UIScrollView *)v;
        if (scroll.bounds.size.width < page.bounds.size.width * 0.8) return;
        if (!largest || scroll.bounds.size.height > largest.bounds.size.height) largest = scroll;
    });
    if (largest) {
        if (!box) {
            box = [SGRPageScrollBox new];
            objc_setAssociatedObject(page, &kPageScrollKey, box,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        box.value = largest;
    }
    return largest;
}

void SGRStickyHeaderUpdateFading(UIView *page, const void *key, NSString *title, UIImage *cover,
                                 UIView *play, UIScrollView *scroll, CGFloat reveal, UIView *fadeView) {
    if (!page) return;
    SGRStickyHeader *header = objc_getAssociatedObject(page, key);
    if (!header) {
        header = [[SGRStickyHeader alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(page, key, header, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Exactly one per page: a second instance left by an earlier page identity (the
    // page view Spotify hands over can change under a pushed page) is taken away, or
    // two pills stack and both show Play.
    for (UIView *sub in [page.subviews copy])
        if ([sub isKindOfClass:SGRStickyHeader.class] && sub != header) [sub removeFromSuperview];
    if (header.superview != page) [page addSubview:header];
    else if (page.subviews.lastObject != header) [page bringSubviewToFront:header];
    if (header.fadeView && header.fadeView != fadeView) header.fadeView.alpha = 1;
    header.fadeView = fadeView;
    header.wanted = title.length > 0 && play != nil;
    header.reveal = isfinite(reveal) ? reveal : 160;
    header.scroll = scroll;
    [header showTitle:title cover:cover play:play];
    [header placeInPage:page];
}

void SGRStickyHeaderUpdate(UIView *page, const void *key, NSString *title, UIImage *cover,
                           UIView *play, UIScrollView *scroll, CGFloat reveal) {
    SGRStickyHeaderUpdateFading(page, key, title, cover, play, scroll, reveal, nil);
}

#pragma mark - the track row decor

@interface SGRRowDecor : UIView
@property (nonatomic, strong) UIView *plate;   // the row's glass card, behind its content
@property (nonatomic, weak) UILabel *title;
@property (nonatomic, strong) UIColor *titleColor;
@property (nonatomic) BOOL staggered;
- (void)showNumber:(NSInteger)number playing:(BOOL)playing paused:(BOOL)paused;
- (void)reset;
@end

@implementation SGRRowDecor {
    UILabel *_number;
    NSInteger _shown;   // the number drawn, 0 while playing, -1 for nothing yet
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = NO;
    _shown = -1;
    _number = [UILabel new];
    _number.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular,
                                                   UIContentSizeCategoryLarge));
    _number.textColor = SGRTertiary();
    _number.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_number];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _number.frame = self.bounds;
}

// Back to nothing drawn: reuse, and the moment a row stops being the playing one.
- (void)reset {
    _shown = -1;
    _number.hidden = YES;
    _number.text = nil;
}

- (void)showNumber:(NSInteger)number playing:(BOOL)playing paused:(BOOL)paused {
    // No equalizer bars (removed at Dieu's word, 2026-12-29): the playing row
    // says so by its accent title alone, and its number hides while it plays.
    // Deterministic every pass, never cached on the number alone.
    (void)paused;
    _shown = playing ? 0 : number;
    _number.hidden = playing || number <= 0;
    _number.text = playing || number <= 0 ? nil : [NSString stringWithFormat:@"%ld", (long)number];
}

@end

// A track change does not lay the visible rows out again, so without this the old
// row keeps its bars and accent until it scrolls. On every player change the visible
// cells of every list on screen are asked to lay out, and each pass re-decides.
@interface SGRRowRefreshWatcher : NSObject <SGPlayerStateObserver>
@end
@implementation SGRRowRefreshWatcher {
    NSString *_uri;
    BOOL _paused;
    BOOL _scheduled;
}
- (void)playerStateDidChange:(SPTPlayerState *)state {
    // Only a new track or a pause flip moves the accent. Player changes also fire for
    // loading/shuffle/context, and the old code walked every window's whole tree for
    // each -- during a scroll, with a track change landing mid-fling, that walk and the
    // relayout of every visible cell is main-thread time the scroll cannot spare.
    NSString *uri = SGURIString(state.track.URI);
    if ([uri isEqualToString:_uri] && state.isPaused == _paused) return;
    _uri = [uri copy];
    _paused = state.isPaused;
    if (_scheduled) return;   // coalesce a burst (skip, skip) into one walk
    _scheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_scheduled = NO;
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            if (window.hidden || window.windowLevel != UIWindowLevelNormal) continue;
            SGForEachView(window, ^(UIView *v) {
                if ([v isKindOfClass:UICollectionView.class])
                    for (UIView *cell in [(UICollectionView *)v visibleCells]) [cell setNeedsLayout];
                else if ([v isKindOfClass:UITableView.class])
                    for (UIView *cell in [(UITableView *)v visibleCells]) [cell setNeedsLayout];
            });
        }
    });
}
@end

// Transparent iOS glass for a track row (Dieu, 2026-12-29: "Make this transtiplant and
// iOS glass"): a translucent white film with a hairline light border and a soft top
// highlight, inset like the card it replaces, so the artwork field / chosen background
// shows through. Cheap glass on purpose -- no per-row blur view, which would tax a
// scrolling list; the header chips and action circles keep the real glass material.
// Reduce Transparency gets a more solid film so text stays readable.
static UIView *glassPlate(SGRRowDecor *decor, UIView *row) {
    UIView *plate = decor.plate;
    if (!plate) {
        plate = [UIView new];
        plate.userInteractionEnabled = NO;
        plate.isAccessibilityElement = NO;
        plate.layer.borderWidth = 0.5;
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        CAGradientLayer *sheen = [CAGradientLayer layer];
        sheen.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.10].CGColor,
                         (id)[UIColor colorWithWhite:1 alpha:0.02].CGColor];
        sheen.cornerCurve = kCACornerCurveContinuous;
        sheen.masksToBounds = YES;
        [plate.layer addSublayer:sheen];
        objc_setAssociatedObject(plate, @selector(glassPlate), sheen, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        decor.plate = plate;
    }
    BOOL solid = SGRReduceTransparency();
    plate.backgroundColor = [UIColor colorWithWhite:1 alpha:solid ? 0.22 : 0.09];
    plate.layer.borderColor = [UIColor colorWithWhite:1 alpha:solid ? 0.28 : 0.16].CGColor;
    plate.layer.cornerRadius = SGRRadiusCardValue();
    if (plate.superview != row) [row insertSubview:plate atIndex:0];
    else if (row.subviews.firstObject != plate) [row insertSubview:plate atIndex:0];
    CGRect frame = CGRectInset(row.bounds, 12, 3);
    if (!CGRectEqualToRect(plate.frame, frame)) plate.frame = frame;
    CAGradientLayer *sheen = objc_getAssociatedObject(plate, @selector(glassPlate));
    sheen.frame = plate.bounds;
    sheen.cornerRadius = plate.layer.cornerRadius;
    return plate;
}

void SGRDecorateTrackRow(UIView *cell, const void *key, UIView *row, CGRect frame, NSInteger number,
                         BOOL playing, BOOL paused, UILabel *title, NSInteger stagger) {
    if (!cell || !row) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        static SGRRowRefreshWatcher *watcher;
        watcher = [SGRRowRefreshWatcher new];
        SGAddPlayerStateObserver(watcher);
    });
    SGRRowDecor *decor = objc_getAssociatedObject(cell, key);
    if (!decor) {
        decor = [[SGRRowDecor alloc] initWithFrame:frame];
        objc_setAssociatedObject(cell, key, decor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (decor.superview != row) [row addSubview:decor];
    // Callers pass the cover's frame with number 0 in cover mode; with no bars
    // to place, the decor draws nothing there and the accent title does the rest.
    if (!CGRectEqualToRect(decor.frame, frame)) decor.frame = frame;
    [decor showNumber:number playing:playing paused:paused];
    // The glass card replaces the row's opaque paint: clear a dark opaque row fill
    // (Spotify's surface, not just the base #121212) so the field shows through the
    // film and around the card's inset. Light/opaque accent fills are left alone.
    UIColor *paint = row.backgroundColor;
    CGFloat pr = 0, pg = 0, pb = 0, pa = 0;
    if (paint && [paint getRed:&pr green:&pg blue:&pb alpha:&pa] && pa > 0.9
        && pr + pg + pb < 0.75) row.backgroundColor = UIColor.clearColor;
    glassPlate(decor, row);

    // The playing track's title in the accent; its own color is kept to put back, and only while
    // the label still wears the accent this set.
    if (title && decor.title != title) {
        if (decor.title && [decor.title.textColor isEqual:SGRAccent()] && decor.titleColor)
            decor.title.textColor = decor.titleColor;
        decor.title = title;
        // Never keep the accent as the color to restore to: a label first seen while
        // already accented (reuse) would stay accented on every later track.
        decor.titleColor = [title.textColor isEqual:SGRAccent()] ? SGRPrimary() : title.textColor;
    }
    if (title) {
        UIColor *want = playing ? SGRAccent() : decor.titleColor;
        if (want && ![title.textColor isEqual:want]) title.textColor = want;
    }

    // The first screenful rises in, a row at a time; a reused cell never staggers again.
    if (stagger >= 0 && !decor.staggered && cell.window && !SGRReduceMotion()) {
        decor.staggered = YES;
        cell.alpha = 0;
        cell.transform = CGAffineTransformMakeTranslation(0, 10);
        [UIView animateWithDuration:0.45 delay:MIN(stagger, 10) * 0.035
             usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:0 animations:^{
            cell.alpha = 1;
            cell.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else if (stagger >= 0) {
        decor.staggered = YES;
    }
}

void SGRRowDecorRestore(UIView *cell, const void *key) {
    SGRRowDecor *decor = objc_getAssociatedObject(cell, key);
    if (!decor) return;
    if (decor.title && [decor.title.textColor isEqual:SGRAccent()] && decor.titleColor)
        decor.title.textColor = decor.titleColor;
    decor.title = nil;
    decor.titleColor = nil;
    [decor.plate removeFromSuperview];
    [decor reset];
    [decor removeFromSuperview];
}

BOOL SGRRowIsPlaying(NSString *title, NSString *artist, BOOL *paused) {
    if (paused) *paused = NO;
    SGShownTrack *track = SGShownTrackNow();
    if (!track.current || !title.length || ![track.title isEqualToString:title]) return NO;
    if (artist.length && track.artist.length) {
        // Exact, or the same first artist: a substring test lit a same-title row by
        // an artist whose name merely contained the playing one's.
        NSString *norm = [[artist stringByReplacingOccurrencesOfString:@" & " withString:@", "]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *trackNorm = [[track.artist stringByReplacingOccurrencesOfString:@" & " withString:@", "]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *first = [norm componentsSeparatedByString:@", "].firstObject;
        NSString *trackFirst = [trackNorm componentsSeparatedByString:@", "].firstObject;
        if ([norm caseInsensitiveCompare:trackNorm] != NSOrderedSame
            && [first caseInsensitiveCompare:trackFirst] != NSOrderedSame) return NO;
    }
    if (paused) *paused = SGPlayerState().isPaused;
    return YES;
}
