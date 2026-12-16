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
@property (nonatomic, weak) UIScrollView *scroll;
@property (nonatomic) CGFloat reveal;
@property (nonatomic) BOOL wanted;   // a title and a play control to show, once scrolled to it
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
    static char kGlassKey;
    SGRGlassCapsuleInside(self, &kGlassKey, self.bounds.size, NO);
    CGFloat height = self.bounds.size.height;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat playWidth = _play.hidden ? 0 : MIN(MAX(104, [_play sgr_width]), self.bounds.size.width * 0.42);
    CGFloat coverSide = MIN(height - 8, round(kStickyCover * SGRRowCoverScale()));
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
    CGRect frame = CGRectMake(kStickyInset, top + SGRGlassCircleSize + kStickyGap,
                              MAX(0, page.bounds.size.width - 2 * kStickyInset), kStickyHeight);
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
    CGFloat reveal = MAX(self.reveal, 160);
    CGFloat shown = self.wanted && self.scroll ? MIN(1, MAX(0, (offset - reveal) / 48)) : 0;
    if (fabs(self.alpha - shown) > 0.01) self.alpha = shown;
    self.hidden = shown <= 0.01;
    self.userInteractionEnabled = shown > 0.6;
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
    [self sgr_updateVisibility];
}

- (void)dealloc {
    if (_watching) [_scroll removeObserver:self forKeyPath:@"contentOffset"];
}

@end

UIScrollView *SGRPageScrollView(UIView *page) {
    __block UIScrollView *largest = nil;
    SGForEachView(page, ^(UIView *v) {
        if (![v isKindOfClass:UIScrollView.class]) return;
        UIScrollView *scroll = (UIScrollView *)v;
        if (scroll.bounds.size.width < page.bounds.size.width * 0.8) return;
        if (!largest || scroll.bounds.size.height > largest.bounds.size.height) largest = scroll;
    });
    return largest;
}

void SGRStickyHeaderUpdate(UIView *page, const void *key, NSString *title, UIImage *cover,
                           UIView *play, UIScrollView *scroll, CGFloat reveal) {
    if (!page) return;
    SGRStickyHeader *header = objc_getAssociatedObject(page, key);
    if (!header) {
        header = [[SGRStickyHeader alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(page, key, header, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (header.superview != page) [page addSubview:header];
    header.wanted = title.length > 0 && play != nil;
    header.reveal = reveal;
    header.scroll = scroll;
    [header showTitle:title cover:cover play:play];
    [header placeInPage:page];
}

#pragma mark - the track row decor

@interface SGRRowDecor : UIView
@property (nonatomic, weak) UILabel *title;
@property (nonatomic, strong) UIColor *titleColor;
@property (nonatomic) BOOL staggered;
- (void)showNumber:(NSInteger)number playing:(BOOL)playing paused:(BOOL)paused;
@end

@implementation SGRRowDecor {
    UILabel *_number;
    CALayer *_chip;     // the dark scrim the bars sit on when they are over a cover
    NSArray<CALayer *> *_bars;
    NSInteger _shown;   // the number drawn, 0 for the bars, -1 for nothing yet
    BOOL _barsMoving;
    BOOL _overCover;    // no number: the frame is a cover, and the bars are a chip on it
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
    _chip = [CALayer layer];
    _chip.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45].CGColor;
    _chip.cornerRadius = 5;
    _chip.cornerCurve = kCACornerCurveContinuous;
    _chip.hidden = YES;
    [self.layer addSublayer:_chip];
    NSMutableArray<CALayer *> *bars = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        CALayer *bar = [CALayer layer];
        bar.backgroundColor = SGRAccent().CGColor;
        bar.cornerRadius = 1.25;
        bar.hidden = YES;
        [self.layer addSublayer:bar];
        [bars addObject:bar];
    }
    _bars = bars;
    return self;
}

// Minimal, the way Dieu asked after the first version: three thin bars 10pt tall at
// most. In a number gutter they stand where the number stood; over a cover they are a
// small dark chip at its bottom leading corner, never giant bars across the artwork.
- (void)layoutSubviews {
    [super layoutSubviews];
    _number.frame = self.bounds;
    CGFloat width = 2.5, gap = 2, total = 3 * width + 2 * gap, height = 10;
    CGRect area;
    if (_overCover) {
        area = CGRectMake(4, self.bounds.size.height - 20, 20, 16);
        _chip.frame = area;
    } else {
        area = CGRectMake((self.bounds.size.width - total) / 2,
                          (self.bounds.size.height - height) / 2, total, height);
    }
    CGFloat x = CGRectGetMidX(area) - total / 2, base = CGRectGetMidY(area) + height / 2;
    for (CALayer *bar in _bars) {
        bar.frame = CGRectMake(x, base - height, width, height);
        bar.anchorPoint = CGPointMake(0.5, 1);
        bar.position = CGPointMake(x + width / 2, base);
        x += width + gap;
    }
}

- (void)showNumber:(NSInteger)number playing:(BOOL)playing paused:(BOOL)paused {
    NSInteger want = playing ? 0 : number;
    if (_overCover != (number <= 0)) [self setNeedsLayout];
    _overCover = number <= 0;
    _chip.hidden = !(playing && _overCover);
    if (_shown != want) {
        _shown = want;
        _number.hidden = playing || number <= 0;
        _number.text = playing || number <= 0 ? nil : [NSString stringWithFormat:@"%ld", (long)number];
        for (CALayer *bar in _bars) bar.hidden = !playing;
        if (playing) [self setNeedsLayout];
    }
    BOOL moving = playing && !paused && !SGRReduceMotion() && self.window != nil;
    if (moving == _barsMoving) return;
    _barsMoving = moving;
    // Each bar breathes at its own pace from the baseline, as a playing row's does everywhere.
    NSArray<NSNumber *> *scales = @[@0.35, @1.0, @0.55];
    [_bars enumerateObjectsUsingBlock:^(CALayer *bar, NSUInteger i, BOOL *stop) {
        [bar removeAnimationForKey:@"eq"];
        bar.transform = CATransform3DMakeScale(1, scales[i].doubleValue, 1);
        if (!moving) return;
        CABasicAnimation *breath = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
        breath.fromValue = @0.3;
        breath.beginTime = CACurrentMediaTime() + 0.09 * i;
        breath.toValue = @1.0;
        breath.duration = 0.55 + 0.15 * i;
        breath.autoreverses = YES;
        breath.repeatCount = HUGE_VALF;
        breath.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [bar addAnimation:breath forKey:@"eq"];
    }];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window && _barsMoving) {
        _barsMoving = NO;
        for (CALayer *bar in _bars) [bar removeAnimationForKey:@"eq"];
    }
}

@end

void SGRDecorateTrackRow(UIView *cell, const void *key, UIView *row, CGRect frame, NSInteger number,
                         BOOL playing, BOOL paused, UILabel *title, NSInteger stagger) {
    if (!cell || !row) return;
    SGRRowDecor *decor = objc_getAssociatedObject(cell, key);
    if (!decor) {
        decor = [[SGRRowDecor alloc] initWithFrame:frame];
        objc_setAssociatedObject(cell, key, decor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (decor.superview != row) [row addSubview:decor];
    if (!CGRectEqualToRect(decor.frame, frame)) decor.frame = frame;
    [decor showNumber:number playing:playing paused:paused];

    // The playing track's title in the accent; its own color is kept to put back, and only while
    // the label still wears the accent this set.
    if (title && decor.title != title) {
        if (decor.title && [decor.title.textColor isEqual:SGRAccent()] && decor.titleColor)
            decor.title.textColor = decor.titleColor;
        decor.title = title;
        decor.titleColor = title.textColor;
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
    [decor removeFromSuperview];
}

BOOL SGRRowIsPlaying(NSString *title, NSString *artist, BOOL *paused) {
    if (paused) *paused = NO;
    SGShownTrack *track = SGShownTrackNow();
    if (!track.current || !title.length || ![track.title isEqualToString:title]) return NO;
    if (artist.length && track.artist.length
        && ![track.artist localizedCaseInsensitiveContainsString:artist]
        && ![artist localizedCaseInsensitiveContainsString:track.artist]) return NO;
    if (paused) *paused = SGPlayerState().isPaused;
    return YES;
}
