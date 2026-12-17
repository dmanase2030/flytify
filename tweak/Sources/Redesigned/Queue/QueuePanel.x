// The queue the Music app's way, in the player itself: tapping the footer's queue glyph shrinks the
// cover to a thumbnail at the top, beside the title, the artist, a star to like the track and the
// player's own menu button, over a row of pills -- shuffle, repeat and AutoMix, each wired to the
// command Spotify's own controls send -- and the Continue Playing list under them: the playing track
// first, highlighted with the equalizer bars beside its title (never a chip on its cover), then the
// tracks to come from the player's own state, cover, title and artist each, a tap playing that track
// through the player's skip-to command. Tapping the queue glyph again morphs the cover back.
//
// Only the queue changes. The player under it is untouched: the panel stands over the artwork band and
// the title row (faded while it is up, since the panel's header carries the title), and Spotify's
// progress bar, controls, volume row and footer row -- lyrics, devices, queue -- stay pinned under it
// exactly as they were, still Spotify's own controls. This panel shows only under the Apple Music
// theme (Appearance); any other theme keeps Flytify's queue sheet as it was (QueueRows.x), whose
// rows keep their styling either way.
//
// What is not here, because nothing reachable wires it: an autoplay (infinity) toggle -- Spotify's
// state names autoplay tracks but offers no switch for them -- and drag reorder, which only the queue
// sheet's own list can do, so no handle is drawn. The star likes (adds to Liked Songs); whether the
// track is already liked is not read anywhere reachable, so it starts unfilled and fills when tapped.
//
// The tracks come from SPTPlayerState (future, nearest first) through the shared player state, and the
// commands go to the player KaraokeSource captured, the way Live Activity and Head Gestures send theirs.
// Covers come from each track's own metadata picture address, fetched once and kept in a small cache;
// a track naming none keeps a note placeholder. Nothing walks a subtree per layout: the panel lays out
// from its own bounds, and the one bounded look for the title row and the context name happens on open.
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Player/Player.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGLastTrack.h"
#import "Queue.h"

static const CGFloat kMargin = 24;
static const CGFloat kThumbSide = 56;
static const CGFloat kHeaderTop = 8;
static const CGFloat kPillHeight = 36;
static const CGFloat kRowHeight = 60;
static const NSUInteger kMostRows = 50;

static char kTapKey, kQueueBtnKey, kStackKey, kTokenKey;
static BOOL sg_open;
static BOOL sg_moving;
static __weak UIView *sg_host;        // SPTNowPlayingView
static __weak UIView *sg_infoRow;     // the title row, faded while the panel is up
static CGFloat sg_infoAlpha = 1;

// The Apple Music queue shows only under the Apple Music theme (Appearance); every other theme,
// and no theme picked, keeps the normal Flytify queue sheet. Read live, so picking the theme
// applies the next time the player lays out, and leaving it closes an open panel there.
BOOL SGRQueueAppleStyleOn(void) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyThemeName];
    return [theme isEqualToString:@"Apple Music"];
}

#pragma mark - tracks

static NSString *uriOf(SPTPlayerTrack *track) {
    return [track respondsToSelector:@selector(URI)] ? SGURIString(track.URI) : nil;
}

static NSString *titleOf(SPTPlayerTrack *track) {
    NSString *title = [track respondsToSelector:@selector(trackTitle)] ? track.trackTitle : nil;
    if (![title isKindOfClass:NSString.class] || !title.length) {
        id named = [track respondsToSelector:@selector(metadata)] ? track.metadata[@"title"] : nil;
        title = [named isKindOfClass:NSString.class] ? named : @"";
    }
    return title;
}

static NSString *artistOf(SPTPlayerTrack *track) {
    NSString *artist = [track respondsToSelector:@selector(artistName)] ? track.artistName : nil;
    if (![artist isKindOfClass:NSString.class] || !artist.length) {
        id named = [track respondsToSelector:@selector(metadata)] ? track.metadata[@"artist_name"] : nil;
        artist = [named isKindOfClass:NSString.class] ? named : @"";
    }
    return artist;
}

// The playing track first, then the tracks to come, nearest first, capped.
static NSArray<SPTPlayerTrack *> *queueTracks(SPTPlayerState *state) {
    NSMutableArray<SPTPlayerTrack *> *tracks = [NSMutableArray array];
    Class trackClass = objc_getClass("SPTPlayerTrack");
    if (!state || !trackClass) return tracks;
    id current = [state respondsToSelector:@selector(track)] ? state.track : nil;
    if ([current isKindOfClass:trackClass] && titleOf(current).length) [tracks addObject:current];
    id future = [state respondsToSelector:@selector(future)] ? state.future : nil;
    for (id track in [future isKindOfClass:NSArray.class] ? future : @[]) {
        if (tracks.count >= kMostRows) break;
        if ([track isKindOfClass:trackClass] && titleOf(track).length && uriOf(track)) [tracks addObject:track];
    }
    return tracks;
}

static NSCache<NSString *, UIImage *> *coverCache(void) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 40;
        cache.totalCostLimit = 8 * 1024 * 1024;
    });
    return cache;
}

// A row's cover from the picture its metadata names. The token keeps a late answer off a reused row.
static void loadCover(SPTPlayerTrack *track, UIImageView *view) {
    NSString *uri = uriOf(track) ?: titleOf(track);
    objc_setAssociatedObject(view, &kTokenKey, uri, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIImage *kept = [coverCache() objectForKey:uri];
    if (kept) {
        view.image = kept;
        return;
    }
    view.image = SGPlaceholderArtwork(SGRAccent());
    NSDictionary *metadata = [track respondsToSelector:@selector(metadata)] && [track.metadata isKindOfClass:NSDictionary.class]
        ? track.metadata : nil;
    // Metadata names the cover as spotify:image:<id> (the usual shape), an https i.scdn.co
    // address, or a local file cover; the old http-only read left every row a placeholder.
    NSString *address = nil;
    NSMutableArray *candidates = [NSMutableArray array];
    for (NSString *field in @[@"image_xlarge_url", @"image_large_url", @"image_url",
                              @"album_image_url", @"image", @"artwork_url"]) {
        if (metadata[field]) [candidates addObject:metadata[field]];
    }
    [candidates addObjectsFromArray:metadata.allValues ?: @[]];
    for (id value in candidates) {
        if (![value isKindOfClass:NSString.class] || ![value length]) continue;
        if ([value hasPrefix:@"spotify:image:"] && [value length] > 14) {
            address = [@"https://i.scdn.co/image/" stringByAppendingString:[value substringFromIndex:14]];
            break;
        }
        if ([value hasPrefix:@"https://i.scdn.co/"] || [value hasPrefix:@"https://"]) { address = value; break; }
    }
    NSURL *url = address ? [NSURL URLWithString:address] : nil;
    if (!url) {
        SGLog(@"redesign queue: no cover named for %@", titleOf(track));
        return;
    }
    __weak UIImageView *weakView = view;
    [[[NSURLSession sharedSession] dataTaskWithURL:url
                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = nil;
        if (data.length) {
            CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
            if (source) {
                NSDictionary *options = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                                          (id)kCGImageSourceThumbnailMaxPixelSize: @192,
                                          (id)kCGImageSourceCreateThumbnailWithTransform: @YES};
                CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
                if (thumb) { image = [UIImage imageWithCGImage:thumb]; CGImageRelease(thumb); }
                CFRelease(source);
            }
            if (!image) image = [UIImage imageWithData:data];
        }
        if (!image) return;
        [coverCache() setObject:image forKey:uri cost:(NSUInteger)(image.size.width * image.size.height * 4)];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *row = weakView;
            if (row && [objc_getAssociatedObject(row, &kTokenKey) isEqual:uri]) row.image = image;
        });
    }] resume];
}

#pragma mark - the equalizer beside the title

// Three accent bars, still while paused or under Reduce Motion. Beside the title text, never on a cover.
@interface SGRQueueBars : UIView
@property (nonatomic) BOOL playing;
@end

@implementation SGRQueueBars {
    NSArray<CALayer *> *_bars;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    NSMutableArray<CALayer *> *bars = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        CALayer *bar = [CALayer layer];
        bar.cornerRadius = 1.25;
        [self.layer addSublayer:bar];
        [bars addObject:bar];
    }
    _bars = bars;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = 2.5, gap = 2, height = self.bounds.size.height;
    for (NSUInteger i = 0; i < _bars.count; i++) {
        CALayer *bar = _bars[i];
        bar.backgroundColor = SGRAccent().CGColor;
        CGFloat tall = height * (i == 1 ? 0.65 : 1);
        bar.frame = CGRectMake(i * (width + gap), height - tall, width, tall);
    }
    [self refresh];
}

- (void)setPlaying:(BOOL)playing {
    if (_playing == playing) return;
    _playing = playing;
    [self refresh];
}

- (void)refresh {
    BOOL move = _playing && !UIAccessibilityIsReduceMotionEnabled() && self.window;
    for (NSUInteger i = 0; i < _bars.count; i++) {
        CALayer *bar = _bars[i];
        [bar removeAnimationForKey:@"bounce"];
        if (!move) continue;
        CABasicAnimation *bounce = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
        bounce.fromValue = @0.35;
        bounce.toValue = @1;
        bounce.duration = 0.42 + i * 0.13;
        bounce.autoreverses = YES;
        bounce.repeatCount = HUGE_VALF;
        bounce.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [bar addAnimation:bounce forKey:@"bounce"];
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self refresh];
}

@end

#pragma mark - the panel

@interface SGRQueuePanel : UIView <UITableViewDataSource, UITableViewDelegate, SGPlayerStateObserver>
@property (nonatomic, readonly) UIImageView *thumb;
- (void)refresh;
- (void)placeIn:(UIView *)host bottom:(CGFloat)bottom;
- (void)setContextName:(NSString *)name;
@end

@implementation SGRQueuePanel {
    UIImageView *_thumb;
    UILabel *_title, *_artist, *_heading, *_from;
    UIButton *_star, *_more;
    NSArray<UIButton *> *_pills;
    UITableView *_list;
    NSArray<SPTPlayerTrack *> *_tracks;
    BOOL _liked;
    NSString *_likedURI;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.78];
    self.accessibilityIdentifier = @"flytify.queuePanel";
    self.accessibilityLabel = @"Queue";

    _thumb = [UIImageView new];
    _thumb.contentMode = UIViewContentModeScaleAspectFill;
    _thumb.clipsToBounds = YES;
    _thumb.layer.cornerRadius = 8;
    _thumb.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_thumb];

    _title = [self labelWithSize:17 weight:UIFontWeightBold color:SGRPrimary()];
    _artist = [self labelWithSize:15 weight:UIFontWeightRegular color:SGRSecondary()];

    _star = [self glyphButton:@"star" label:@"Like this song" action:@selector(starTapped)];
    _more = [self glyphButton:@"ellipsis" label:@"More" action:@selector(moreTapped)];

    NSMutableArray<UIButton *> *pills = [NSMutableArray array];
    NSArray *specs = @[@[@"shuffle", @"Shuffle"], @[@"repeat", @"Repeat"], @[@"waveform", @"AutoMix"]];
    for (NSUInteger i = 0; i < specs.count; i++) {
        UIButton *pill = [UIButton buttonWithType:UIButtonTypeCustom];
        pill.tag = (NSInteger)i;
        pill.layer.cornerRadius = kPillHeight / 2;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.accessibilityLabel = specs[i][1];
        [pill addTarget:self action:@selector(pillTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:pill];
        [pills addObject:pill];
    }
    _pills = pills;

    _heading = [self labelWithSize:20 weight:UIFontWeightBold color:SGRPrimary()];
    _heading.text = @"Continue Playing";
    _from = [self labelWithSize:13 weight:UIFontWeightRegular color:SGRSecondary()];

    _list = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _list.backgroundColor = UIColor.clearColor;
    _list.separatorColor = [UIColor colorWithWhite:1 alpha:0.08];
    _list.separatorInset = UIEdgeInsetsMake(0, kMargin + 48 + 12, 0, kMargin);
    _list.rowHeight = kRowHeight;
    _list.dataSource = self;
    _list.delegate = self;
    _list.showsVerticalScrollIndicator = NO;
    _list.separatorStyle = UITableViewCellSeparatorStyleNone;
    _list.accessibilityIdentifier = @"flytify.queuePanelList";
    [_list registerClass:UITableViewCell.class forCellReuseIdentifier:@"queue"];
    [self addSubview:_list];

    SGAddPlayerStateObserver(self);
    return self;
}

- (UILabel *)labelWithSize:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.numberOfLines = 1;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:label];
    return label;
}

- (UIButton *)glyphButton:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    [button setImage:[UIImage systemImageNamed:symbol withConfiguration:config] forState:UIControlStateNormal];
    button.tintColor = SGRPrimary();
    button.accessibilityLabel = label;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (UIImageView *)thumb { return _thumb; }

- (void)setContextName:(NSString *)name {
    _from.text = name.length ? [NSString stringWithFormat:@"From %@", name] : nil;
    [self setNeedsLayout];
}

// The panel stands from the top of the player to the progress bar: `bottom` is where the duration
// unit starts, so the scrubber, controls, volume and footer under it are Spotify's, untouched.
- (void)placeIn:(UIView *)host bottom:(CGFloat)bottom {
    // Below the header row, so the down arrow and the menu stay reachable while the queue is up.
    CGFloat top = host.safeAreaInsets.top + 48;
    CGRect frame = CGRectMake(0, top, host.bounds.size.width, MAX(0, bottom - top));
    if (!CGRectEqualToRect(self.frame, frame)) self.frame = frame;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat lead = rtl ? width - kMargin - kThumbSide : kMargin;
    _thumb.frame = CGRectMake(lead, kHeaderTop, kThumbSide, kThumbSide);
    CGFloat buttons = 44 * 2;
    CGFloat textX = rtl ? kMargin + buttons : kMargin + kThumbSide + 14;
    CGFloat textWidth = MAX(0, width - kMargin * 2 - kThumbSide - 14 - buttons);
    _title.frame = CGRectMake(textX, kHeaderTop + 6, textWidth, 22);
    _artist.frame = CGRectMake(textX, kHeaderTop + 30, textWidth, 20);
    CGFloat starX = rtl ? kMargin + 44 : width - kMargin - buttons;
    _star.frame = CGRectMake(starX, kHeaderTop + 6, 44, 44);
    _more.frame = CGRectMake(rtl ? kMargin : width - kMargin - 44, kHeaderTop + 6, 44, 44);

    CGFloat pillY = kHeaderTop + kThumbSide + 18;
    CGFloat pillWidth = (width - kMargin * 2 - 20) / 3;
    for (NSUInteger i = 0; i < _pills.count; i++) {
        CGFloat x = kMargin + i * (pillWidth + 10);
        if (rtl) x = width - kMargin - pillWidth - i * (pillWidth + 10);
        _pills[i].frame = CGRectMake(x, pillY, pillWidth, kPillHeight);
    }

    CGFloat headingY = pillY + kPillHeight + 22;
    _heading.frame = CGRectMake(kMargin, headingY, width - kMargin * 2, 26);
    _heading.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    _from.frame = CGRectMake(kMargin, headingY + 28, width - kMargin * 2, 18);
    _from.textAlignment = _heading.textAlignment;
    CGFloat listY = headingY + (_from.text.length ? 52 : 34);
    _list.frame = CGRectMake(0, listY, width, MAX(0, height - listY));
}

#pragma mark state

- (void)refresh {
    SPTPlayerState *state = SGPlayerState();
    _tracks = queueTracks(state);
    SPTPlayerTrack *current = _tracks.firstObject;
    _title.text = current ? titleOf(current) : @"Nothing playing";
    _artist.text = current ? artistOf(current) : @"";
    if (![_likedURI isEqualToString:uriOf(current)]) {
        _liked = NO;
        _likedURI = [uriOf(current) copy];
    }
    [self paintStar];
    if (current) {
        NSString *artURI = nil;
        UIImage *art = SGRNowPlayingArtwork(&artURI, NULL);
        if (art && [artURI isEqualToString:uriOf(current)]) {
            objc_setAssociatedObject(_thumb, &kTokenKey, uriOf(current), OBJC_ASSOCIATION_COPY_NONATOMIC);
            _thumb.image = art;
        } else loadCover(current, _thumb);
    }
    else _thumb.image = SGPlaceholderArtwork(SGRAccent());
    [self paintPills:state];
    [_list reloadData];
    [self setNeedsLayout];
}

- (void)paintStar {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    [_star setImage:[UIImage systemImageNamed:_liked ? @"star.fill" : @"star" withConfiguration:config]
           forState:UIControlStateNormal];
    _star.tintColor = _liked ? SGRAccent() : SGRPrimary();
}

- (void)paintPill:(UIButton *)pill symbol:(NSString *)symbol on:(BOOL)on {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
    [pill setImage:[UIImage systemImageNamed:symbol withConfiguration:config] forState:UIControlStateNormal];
    pill.backgroundColor = on ? SGRAccent() : [UIColor colorWithWhite:1 alpha:0.12];
    pill.tintColor = on ? UIColor.whiteColor : SGRPrimary();
}

- (void)paintPills:(SPTPlayerState *)state {
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    BOOL shuffle = [options respondsToSelector:@selector(shufflingContext)] && options.shufflingContext;
    BOOL repeatTrack = [options respondsToSelector:@selector(repeatingTrack)] && options.repeatingTrack;
    BOOL repeatContext = [options respondsToSelector:@selector(repeatingContext)] && options.repeatingContext;
    [self paintPill:_pills[0] symbol:@"shuffle" on:shuffle];
    [self paintPill:_pills[1] symbol:repeatTrack ? @"repeat.1" : @"repeat" on:repeatTrack || repeatContext];
    [self paintPill:_pills[2] symbol:@"waveform" on:SGFlag(SGKeyAutoMix, NO)];
    _pills[0].accessibilityValue = shuffle ? @"On" : @"Off";
    _pills[1].accessibilityValue = repeatTrack ? @"Repeat one" : repeatContext ? @"Repeat all" : @"Off";
    _pills[2].accessibilityValue = SGFlag(SGKeyAutoMix, NO) ? @"On" : @"Off";
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (sg_open && self.window) [self refresh];
}

#pragma mark actions

- (void)starTapped {
    SGRTapHaptic();
    if (_liked) return;
    if (SGLikePlayingTrack()) {
        _liked = YES;
        [self paintStar];
    }
}

// The player's own menu button, pressed for real, so the menu is Spotify's (and the mod's over it).
- (void)moreTapped {
    SGRTapHaptic();
    UIView *host = sg_host;
    __block UIControl *menu = nil;
    if (host) SGForEachView(host, ^(UIView *view) {
        if (!menu && [view.accessibilityIdentifier isEqualToString:@"Context menu"]
            && [view isKindOfClass:UIControl.class]) menu = (UIControl *)view;
    });
    if (menu) [menu sendActionsForControlEvents:UIControlEventTouchUpInside];
    else SGLog(@"redesign queue: no menu button found in the player");
}

- (void)pillTapped:(UIButton *)pill {
    SGRTapHaptic();
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerState *state = SGPlayerState();
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    switch (pill.tag) {
        case 0:
            if ([player respondsToSelector:@selector(setShufflingContext:)])
                [player setShufflingContext:!options.shufflingContext];
            break;
        case 1:
            // Off, then the playlist or album, then the track, then off, the way Spotify's button goes.
            if (options.repeatingTrack) {
                [player setRepeatingTrack:NO];
                [player setRepeatingContext:NO];
            } else if (options.repeatingContext) {
                [player setRepeatingTrack:YES];
            } else {
                [player setRepeatingContext:YES];
            }
            break;
        default: {
            BOOL on = !SGFlag(SGKeyAutoMix, NO);
            SGSetEnabled(SGKeyAutoMix, on);
            SGAutoMixApply(on);
            break;
        }
    }
    // The state report follows the command; paint again shortly in case it lands without a change
    // the observer counts (repeat is not in its key).
    __weak SGRQueuePanel *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [weakSelf refresh]; });
}

#pragma mark list

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_tracks.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"queue" forIndexPath:indexPath];
    SPTPlayerTrack *track = _tracks[(NSUInteger)indexPath.row];
    BOOL current = indexPath.row == 0;
    cell.backgroundColor = UIColor.clearColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    for (UIView *sub in [cell.contentView.subviews copy]) [sub removeFromSuperview];

    BOOL rtl = cell.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat width = tableView.bounds.size.width;
    cell.accessibilityIdentifier = @"flytify.queuePanelRow";
    UIView *card = [[UIView alloc] initWithFrame:CGRectInset(cell.bounds, 12, 3)];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.userInteractionEnabled = NO;
    [cell.contentView addSubview:card];
    UIImageView *cover = [[UIImageView alloc] initWithFrame:CGRectMake(
        rtl ? width - kMargin - 48 : kMargin, 6, 48, 48)];
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    cover.layer.cornerRadius = 6;
    cover.layer.cornerCurve = kCACornerCurveContinuous;
    [cell.contentView addSubview:cover];
    loadCover(track, cover);

    CGFloat textX = rtl ? kMargin : kMargin + 48 + 12;
    // The current row reserves 24pt at the trailing end for the bars; the title truncates before them.
    CGFloat textWidth = MAX(0, width - kMargin * 2 - 48 - 12 - (current ? 24 : 0));
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(textX, 10, textWidth, 21)];
    title.font = [UIFont systemFontOfSize:16 weight:current ? UIFontWeightSemibold : UIFontWeightRegular];
    title.textColor = current ? SGRAccent() : SGRPrimary();
    title.text = titleOf(track);
    title.numberOfLines = 1;
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    [cell.contentView addSubview:title];

    UILabel *artist = [[UILabel alloc] initWithFrame:CGRectMake(textX, 33, textWidth, 18)];
    artist.font = [UIFont systemFontOfSize:13];
    artist.textColor = SGRSecondary();
    artist.text = artistOf(track);
    artist.numberOfLines = 1;
    artist.lineBreakMode = NSLineBreakByTruncatingTail;
    [cell.contentView addSubview:artist];

    if (current) {
        // The bars in the reserved trailing space, never over the title text.
        CGFloat barsX = rtl ? kMargin : width - kMargin - 12;
        SGRQueueBars *bars = [[SGRQueueBars alloc] initWithFrame:CGRectMake(barsX, 16, 12, 12)];
        bars.playing = SGPlayerState() && !SGPlayerState().isPaused;
        [cell.contentView addSubview:bars];
    }
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", title.text, artist.text];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    SGRTapHaptic();
    id<SPTPlayer> player = SGKaraokePlayer();
    if (indexPath.row == 0) {
        SPTPlayerState *state = SGPlayerState();
        if (state.isPaused) [player resume:nil];
        else [player pause:nil];
        return;
    }
    SPTPlayerTrack *track = _tracks[(NSUInteger)indexPath.row];
    if ([player respondsToSelector:@selector(skipToNextTrackWithOptions:track:)])
        [player skipToNextTrackWithOptions:nil track:track];
    else
        SGLog(@"redesign queue: player cannot skip to %@", titleOf(track));
}

@end

#pragma mark - opening and closing

static SGRQueuePanel *panel(void) {
    static SGRQueuePanel *shared;
    if (!shared) shared = [[SGRQueuePanel alloc] initWithFrame:CGRectZero];
    return shared;
}

// Where the panel ends: the top of the duration unit in the bottom stack, so the progress bar and
// everything under it stay Spotify's. The title row above it is faded while the panel is up.
static CGFloat panelBottom(UIView *host) {
    UIView *stack = SGRFindByIdentifier(host, @"npv.bottomStackView", &kStackKey);
    if (!stack) return host.bounds.size.height * 0.62;
    CGRect stackFrame = [stack convertRect:stack.bounds toView:host];
    CGFloat bottom = CGRectGetMinY(stackFrame);
    sg_infoRow = nil;
    for (UIView *row in stack.subviews) {
        if (row.hidden || row.bounds.size.height < 20) continue;
        if (row.alpha < 0.01 && row != sg_infoRow) continue;   // the faded title row still measures
        __block BOOL isInfo = NO;
        SGForEachView(row, ^(UIView *view) {
            if ([view.accessibilityIdentifier isEqualToString:@"now-playing-title-label"]) isInfo = YES;
        });
        CGRect rowFrame = [row convertRect:row.bounds toView:host];
        if (isInfo) {
            sg_infoRow = row;
            bottom = CGRectGetMaxY(rowFrame);
            break;
        }
    }
    return bottom;
}

// "From <playlist>": the name in the player's header row, where Spotify puts it.
static NSString *contextName(UIView *host) {
    __block NSString *name = nil;
    SGForEachView(host, ^(UIView *view) {
        if (name || ![view isKindOfClass:UILabel.class]) return;
        NSString *text = ((UILabel *)view).text;
        if (!text.length || [text isEqualToString:titleOf(SGPlayerState().track)]) return;
        CGRect frame = [view convertRect:view.bounds toView:host];
        // The header row sits above the artwork, centered, clear of the title row near the bottom.
        if (CGRectGetMinY(frame) < host.safeAreaInsets.top + 60
            && fabs(CGRectGetMidX(frame) - host.bounds.size.width / 2) < 60
            && frame.size.width > 60) name = text;
    });
    return name;
}

static void setOpen(BOOL open, BOOL animated) {
    UIView *host = sg_host;
    if (!host || sg_moving || open == sg_open) return;
    SGRQueuePanel *view = panel();
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    if (open) {
        if (SGRPlayerLyricsOpen()) {
            SGRPlayerToggleLyrics();
            // A lyrics transition in flight can swallow the toggle; ask again once it settles.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (sg_open && SGRPlayerLyricsOpen()) SGRPlayerToggleLyrics();
            });
        }
        sg_open = YES;
        CGFloat bottom = panelBottom(host);
        [view placeIn:host bottom:bottom];
        [view refresh];
        [view setContextName:contextName(host)];
        [host addSubview:view];
        UIView *info = sg_infoRow;
        sg_infoAlpha = info ? info.alpha : 1;
        CGRect coverFrom = SGRPlayerCoverFrameIn(host);
        CGRect thumbTo = [view.thumb convertRect:view.thumb.bounds toView:host];
        BOOL fly = animated && !reduce && !CGRectIsNull(coverFrom) && coverFrom.size.width > 80;
        view.alpha = 0;
        if (fly) {
            UIImageView *flying = [[UIImageView alloc] initWithFrame:coverFrom];
            flying.image = view.thumb.image;
            flying.contentMode = UIViewContentModeScaleAspectFill;
            flying.clipsToBounds = YES;
            flying.layer.cornerRadius = 12;
            flying.layer.cornerCurve = kCACornerCurveContinuous;
            [host addSubview:flying];
            view.thumb.alpha = 0;
            SGRPlayerSetCoverHidden(YES);
            sg_moving = YES;
            [UIView animateWithDuration:0.38 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
                flying.frame = thumbTo;
                flying.layer.cornerRadius = 8;
                view.alpha = 1;
                info.alpha = 0;
            } completion:^(BOOL finished) {
                [flying removeFromSuperview];
                view.thumb.alpha = 1;
                sg_moving = NO;
            }];
        } else {
            SGRPlayerSetCoverHidden(YES);
            [UIView animateWithDuration:animated ? 0.25 : 0 animations:^{
                view.alpha = 1;
                info.alpha = 0;
            }];
        }
        SGLog(@"redesign queue: panel up, %lu tracks", (unsigned long)queueTracks(SGPlayerState()).count);
    } else {
        sg_open = NO;
        UIView *info = sg_infoRow;
        CGRect coverTo = SGRPlayerCoverFrameIn(host);
        CGRect thumbFrom = [view.thumb convertRect:view.thumb.bounds toView:host];
        BOOL fly = animated && !reduce && !CGRectIsNull(coverTo) && coverTo.size.width > 80 && view.superview == host;
        if (fly) {
            UIImageView *flying = [[UIImageView alloc] initWithFrame:thumbFrom];
            flying.image = view.thumb.image;
            flying.contentMode = UIViewContentModeScaleAspectFill;
            flying.clipsToBounds = YES;
            flying.layer.cornerRadius = 8;
            flying.layer.cornerCurve = kCACornerCurveContinuous;
            [host addSubview:flying];
            view.thumb.alpha = 0;
            sg_moving = YES;
            [UIView animateWithDuration:0.38 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
                flying.frame = coverTo;
                flying.layer.cornerRadius = 12;
                view.alpha = 0;
                info.alpha = sg_infoAlpha;
            } completion:^(BOOL finished) {
                [flying removeFromSuperview];
                view.thumb.alpha = 1;
                [view removeFromSuperview];
                SGRPlayerSetCoverHidden(NO);
                sg_moving = NO;
            }];
        } else {
            [UIView animateWithDuration:animated ? 0.2 : 0 animations:^{
                view.alpha = 0;
                info.alpha = sg_infoAlpha;
            } completion:^(BOOL finished) {
                [view removeFromSuperview];
                SGRPlayerSetCoverHidden(NO);
            }];
        }
    }
}

#pragma mark - the queue glyph's tap

// A clear button over Spotify's queue glyph in the footer, only while the Apple Music-like style is
// picked; with Flytify's style it is hidden and the glyph opens Spotify's sheet as before.
@interface SGRQueueTap : UIButton
@end

@implementation SGRQueueTap
- (void)tapped {
    SGRTapHaptic();
    setOpen(!sg_open, YES);
}
@end

static UIView *playerHostOf(UIView *view) {
    for (UIView *v = view; v; v = v.superview) {
        if ([NSStringFromClass(v.class) containsString:@"NowPlayingView"]) return v;
    }
    UIView *best = view;
    for (UIView *v = view; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        if (v.bounds.size.height > 400) best = v;
    }
    return best;
}

%hook _TtC20NowPlaying_ModesImpl18FooterElementsUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    UIView *queue = SGRFindByIdentifier(host, @"QueueButtonNowPlaying", &kQueueBtnKey);
    SGRQueueTap *tap = objc_getAssociatedObject(host, &kTapKey);
    if (!SGRQueueAppleStyleOn() || !queue) {
        if (tap) tap.hidden = YES;
        if (sg_open) setOpen(NO, NO);
        return;
    }
    if (!tap) {
        tap = [SGRQueueTap buttonWithType:UIButtonTypeCustom];
        tap.accessibilityLabel = @"Queue";
        [tap addTarget:tap action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(host, &kTapKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (tap.superview != host) [host addSubview:tap];
    CGRect drawn = [queue convertRect:queue.bounds toView:host];
    CGRect frame = CGRectInset(drawn, -8, -8);
    if (!CGRectEqualToRect(tap.frame, frame)) tap.frame = frame;
    tap.hidden = NO;
    [host bringSubviewToFront:tap];
    sg_host = playerHostOf(host);
}
%end

%hook _TtC19NowPlaying_ViewImpl24NowPlayingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host || host.bounds.size.height < 200) return;
    sg_host = host;
    if (sg_open && SGRPlayerLyricsOpen()) setOpen(NO, YES);
    if (sg_open && !sg_moving) {
        [panel() placeIn:host bottom:panelBottom(host)];
        // A track change can rebuild the title row while the panel is up; fade the new one too.
        UIView *info = sg_infoRow;
        if (info && info.alpha > 0.01) {
            sg_infoAlpha = info.alpha;
            info.alpha = 0;
        }
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    if (sg_open) setOpen(NO, NO);
    %orig;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC20NowPlaying_ModesImpl18FooterElementsUnit",
                       @"_TtC19NowPlaying_ViewImpl24NowPlayingViewController"]);
}
