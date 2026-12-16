// The now playing bar's rows of the redesign, the Mini player section of the Player page
// (Redesigned/Player/PlayerSettings.m puts them there), and its own page: the bar's
// style, cover, progress and shown parts, over a live preview of the playing song.
// Every row applies at once; the bar re-reads the keys on its next layout and the
// change notice makes that happen now (NowPlayingBar.x).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Redesigned/Kit/SGRBridges.h"
#import "Shared/Player/SGLastTrack.h"
#import "NowPlayingBar.h"

NSNotificationName const SGRBarStyleDidChangeNotification = @"SGRBarStyleDidChange";

void SGRBarStyleChanged(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRBarStyleChanged(); });
        return;
    }
    [NSNotificationCenter.defaultCenter postNotificationName:SGRBarStyleDidChangeNotification
                                                      object:nil];
}

NSArray<SGModRow *> *SGRNowPlayingBarRows(void) {
    // The tab bar reads the switch as each scroll goes; a bar minimized when it goes off grows back at once.
    SGModRow *minimize = SGSwitchRow(@"Apple Music style", @"Between two tabs as a page scrolls down", SGRKeyNavbarMinimize);
    minimize.appliesAtOnce = YES;   // the bar refreshes below, as it is flipped
    minimize.changed = ^(BOOL on) {
        if (!on) SGRSetTabBarMinimized(NO, NO);
        SGRRefreshTabBar();
    };
    SGModRow *inlineConnect = SGOptionRow(@"Device button", @"Kept on the bar between the tabs", SGRKeyBarInlineConnect);
    inlineConnect.waitsOn = SGRKeyNavbarMinimize;
    SGModRow *look = SGPageRow(@"Now Playing bar", ^UIViewController *{ return SGRNowPlayingBarPage(); });
    look.subtitle = @"Style, cover, progress and what shows";
    look.isNew = YES;
    look.appliesAtOnce = YES;
    return @[
        SGWithTile(look, @"play.rectangle.fill", UIColor.systemPinkColor),
        minimize,
        inlineConnect,
        SGHideRow(@"Hide the device button", @"On the full now playing bar", SGRHideBarConnect),
        // Spotify's own flag for the bar's save button, forced off: Spotify leaves the button out.
        SGKillRow(@"Hide the like button", @"ios-feature-nowplayingbar.add_button"),
    ];
}

#pragma mark - the preview

// The bar in miniature with the playing song in it, restyled on every change so
// a pick is seen before it is left. Nothing playing: the last track, else a
// placeholder over the accent.
@interface SGRBarPreview : UIView
- (void)refresh;
@end

@implementation SGRBarPreview {
    UIView *_bar;
    UIImageView *_coverImage, *_backdrop;
    UIVisualEffectView *_blur;
    UIView *_dim, *_progress, *_progressFill;
    CAShapeLayer *_ring;
    UILabel *_title, *_artist;
    UIImageView *_play;
    NSString *_artworkOf;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _bar = [UIView new];
    _bar.clipsToBounds = YES;
    _bar.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_bar];
    _backdrop = [UIImageView new];
    _backdrop.contentMode = UIViewContentModeScaleAspectFill;
    _backdrop.clipsToBounds = YES;
    [_bar addSubview:_backdrop];
    _coverImage = [UIImageView new];
    _coverImage.contentMode = UIViewContentModeScaleAspectFill;
    _coverImage.clipsToBounds = YES;
    _coverImage.layer.cornerCurve = kCACornerCurveContinuous;
    [_bar addSubview:_coverImage];
    _blur = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    [_bar addSubview:_blur];
    _dim = [UIView new];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    [_bar addSubview:_dim];
    _title = [UILabel new];
    _title.textColor = UIColor.whiteColor;
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    [_bar addSubview:_title];
    _artist = [UILabel new];
    _artist.textColor = [UIColor colorWithWhite:1 alpha:0.65];
    _artist.font = [UIFont systemFontOfSize:13];
    _artist.lineBreakMode = NSLineBreakByTruncatingTail;
    [_bar addSubview:_artist];
    _play = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"pause.fill"]];
    _play.tintColor = UIColor.whiteColor;
    _play.contentMode = UIViewContentModeScaleAspectFit;
    [_bar addSubview:_play];
    _progress = [UIView new];
    _progress.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
    _progress.clipsToBounds = YES;
    _progressFill = [UIView new];
    [_progress addSubview:_progressFill];
    [_bar addSubview:_progress];
    _ring = [CAShapeLayer layer];
    _ring.fillColor = NULL;
    _ring.lineWidth = 2.5;
    _ring.lineCap = kCALineCapRound;
    [_bar.layer addSublayer:_ring];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh)
                                               name:SGRBarStyleDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh)
                                               name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [self refresh];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)refresh {
    SGShownTrack *shown = SGShownTrackNow();
    _title.text = shown.title ?: @"Nothing playing";
    _artist.text = shown.artist ?: @"";
    NSString *uri = shown.uri;
    if (shown.current && SGRNowPlayingArtwork(NULL, NULL)) {
        _coverImage.image = SGRNowPlayingArtwork(NULL, NULL);
        _artworkOf = uri;
    } else if (shown.artworkURL && ![uri isEqualToString:_artworkOf]) {
        _artworkOf = uri;
        __weak SGRBarPreview *weakSelf = self;
        SGShownTrackArtwork(shown, ^(UIImage *image) {
            SGRBarPreview *preview = weakSelf;
            if (preview && image && [preview->_artworkOf isEqualToString:uri])
                preview->_coverImage.image = image;
        });
    } else if (!shown.artworkURL && !shown.current) {
        _coverImage.image = SGPlaceholderArtwork(SGRAccent());
        _artworkOf = nil;
    }
    [self setNeedsLayout];
}

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(size.width, 104);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    NSInteger barHeight = MIN(2, MAX(0, SGInt(SGRKeyBarHeight, 1)));
    CGFloat height = barHeight == 0 ? 48 : barHeight == 2 ? 68 : 56;
    _bar.frame = CGRectMake(16, (self.bounds.size.height - height) / 2, width - 32, height);
    _bar.layer.cornerRadius = MIN(24, height / 2);
    SGRBarStyle style = (SGRBarStyle)MIN(5, MAX(0, SGInt(SGRKeyBarStyle, 0)));
    BOOL coverBlur = style == SGRBarStyleCoverBlur;
    // The cover doubles as the blur's picture: full-bleed under blur and dim
    // for Cover blur, the small square at the left for every other style. The
    // blur and dim sit between the two, sized to the bar either way.
    _blur.frame = _bar.bounds;
    _dim.frame = _bar.bounds;
    _blur.hidden = !coverBlur;
    _dim.hidden = !coverBlur;
    switch (style) {
        case SGRBarStyleGlass: _bar.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85]; break;
        case SGRBarStyleCoverBlur: _bar.backgroundColor = UIColor.blackColor; break;
        case SGRBarStyleSolidBlack: _bar.backgroundColor = UIColor.blackColor; break;
        case SGRBarStyleAccentTint: _bar.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.35]; break;
        case SGRBarStyleMinimal: _bar.backgroundColor = UIColor.clearColor; break;
        case SGRBarStyleCard:
            _bar.backgroundColor = [UIColor colorWithRed:0x1C / 255.0 green:0x1C / 255.0
                                                    blue:0x1E / 255.0 alpha:1];
            break;
    }
    NSInteger coverSize = MIN(2, MAX(0, SGInt(SGRKeyBarCoverSize, 1)));
    CGFloat side = (height - 16) * (coverSize == 0 ? 0.85 : coverSize == 2 ? 1.15 : 1);
    side = MIN(side, height - 8);
    CGRect coverFrame = CGRectMake(10, (height - side) / 2, side, side);
    _backdrop.frame = _bar.bounds;
    _backdrop.hidden = !coverBlur;
    _backdrop.image = _coverImage.image;
    _coverImage.frame = coverFrame;
    NSInteger shape = MIN(2, MAX(0, SGInt(SGRKeyBarCoverShape, 0)));
    _coverImage.layer.cornerRadius = shape == 1 ? side / 2 : shape == 2 ? 0 : MIN(10, side / 4);
    // Backdrop, blur and dim behind everything else in the bar.
    [_bar sendSubviewToBack:_dim];
    [_bar sendSubviewToBack:_blur];
    [_bar sendSubviewToBack:_backdrop];
    _play.frame = CGRectMake(_bar.bounds.size.width - 44, (height - 24) / 2, 24, 24);
    CGFloat textX = CGRectGetMaxX(coverFrame) + 12;
    CGFloat textWidth = CGRectGetMinX(_play.frame) - 10 - textX;
    BOOL showArtist = !SGHidden(SGRKeyBarHideArtist) && _artist.text.length;
    CGFloat titleHeight = ceil(_title.font.lineHeight);
    CGFloat artistHeight = showArtist ? ceil(_artist.font.lineHeight) : 0;
    CGFloat top = (height - titleHeight - artistHeight) / 2;
    _title.frame = CGRectMake(textX, top, textWidth, titleHeight);
    _artist.frame = CGRectMake(textX, top + titleHeight, textWidth, artistHeight);
    _artist.hidden = !showArtist;
    NSInteger progressStyle = MIN(2, MAX(0, SGInt(SGRKeyBarProgress, 0)));
    _progress.hidden = progressStyle != 0;
    _progress.frame = CGRectMake(textX, height - 7, MAX(0, textWidth - 40), 2);
    _progress.layer.cornerRadius = 1;
    _progressFill.backgroundColor = SGRAccent();
    _progressFill.frame = CGRectMake(0, 0, _progress.bounds.size.width * 0.4, 2);
    _ring.hidden = progressStyle != 2;
    if (progressStyle == 2) {
        CGRect box = CGRectInset(coverFrame, 1.5, 1.5);
        _ring.frame = _bar.bounds;
        _ring.path = [UIBezierPath bezierPathWithRoundedRect:box
                                                cornerRadius:(shape == 1 ? box.size.width / 2
                                                              : shape == 2 ? 0 : MIN(10, box.size.width / 4)) + 1.5].CGPath;
        _ring.strokeColor = SGRAccent().CGColor;
        _ring.strokeStart = 0;
        _ring.strokeEnd = 0.4;
    }
}

@end

#pragma mark - the page

static SGModRow *barChoice(NSString *title, NSString *subtitle, NSString *key,
                           NSArray<NSString *> *choices, NSInteger fallback,
                           NSArray<NSString *> *notes) {
    SGModRow *row = SGChoiceRow(title, subtitle, key, choices, fallback);
    row.choiceNotes = notes;
    row.appliesAtOnce = YES;
    row.isNew = YES;
    row.chosen = ^(NSInteger index) { SGRBarStyleChanged(); };
    return row;
}

UIViewController *SGRNowPlayingBarPage(void) {
    SGModRow *style = barChoice(@"Style", @"How the bar itself looks", SGRKeyBarStyle,
        @[@"Glass", @"Cover blur", @"Solid black", @"Accent tint", @"Minimal", @"Card"], 0,
        @[@"The shipped glass card", @"The playing cover, blurred across the whole bar",
          @"Flat black", @"Your accent color, washed over the bar",
          @"No background at all, just the song and controls",
          @"Flat dark card, like the menus"]);
    SGModRow *shape = barChoice(@"Cover shape", nil, SGRKeyBarCoverShape,
        @[@"Rounded square", @"Circle", @"Square"], 0, nil);
    SGModRow *size = barChoice(@"Cover size", nil, SGRKeyBarCoverSize,
        @[@"Small", @"Medium", @"Large"], 1, nil);
    SGModRow *height = barChoice(@"Bar height", nil, SGRKeyBarHeight,
        @[@"Compact", @"Regular", @"Large"], 1, nil);
    SGModRow *progress = barChoice(@"Progress", nil, SGRKeyBarProgress,
        @[@"Line", @"Hidden", @"Around cover"], 0,
        @[@"Under the title, as shipped", @"No progress shown",
          @"A ring round the cover, filling with the song"]);
    SGModRow *artist = SGShownRow(@"Show artist", @"Under the title", SGRKeyBarHideArtist);
    artist.appliesAtOnce = YES;
    artist.isNew = YES;
    artist.changed = ^(BOOL on) { SGRBarStyleChanged(); };
    SGModRow *like = SGShownRow(@"Show like button", @"The add button on the bar", SGRKeyBarHideLike);
    like.appliesAtOnce = YES;
    like.isNew = YES;
    like.changed = ^(BOOL on) { SGRBarStyleChanged(); };
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Now Playing bar"
                                                 intro:@"Applies at once. The preview is the song playing now."
                                              sections:@[
        SGSection(@"Style", @[SGWithTile(style, @"rectangle.roundedtop.fill", UIColor.systemPinkColor)]),
        SGSection(@"Cover", @[SGWithTile(shape, @"square.on.circle", UIColor.systemPinkColor),
                              SGWithTile(size, @"arrow.up.left.and.arrow.down.right", UIColor.systemPinkColor),
                              SGWithTile(height, @"arrow.up.and.down", UIColor.systemPinkColor)]),
        SGSection(@"Progress and parts",
                  @[SGWithTile(progress, @"chart.line.uptrend.xyaxis", UIColor.systemPinkColor),
                    SGWithTile(artist, @"person.fill", UIColor.systemPinkColor),
                    SGWithTile(like, @"heart.fill", UIColor.systemPinkColor)]),
    ] footer:@"Cover blur fills the whole bar and dims under the words. "
              @"There is no queue button on Spotify's bar to show or hide."];
    page.homeHeader = [SGRBarPreview new];
    return page;
}
