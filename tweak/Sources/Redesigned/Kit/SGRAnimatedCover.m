#import "Core/SGCore.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGLastTrack.h"
// The Albums page's Animated covers switch (Redesigned/Album/Album.h), read by key.
#define SGRKeyAlbumMotion @"spotifyglass.redesign.album.motion"
#import "SGRAnimatedCover.h"
#import "SGRTokens.h"
#import <AVFoundation/AVFoundation.h>

BOOL SGRAnimatedCoversEverywhereOn(void) {
    return SGEnabled(SGRKeyAnimatedCoversEverywhere) && SGEnabled(SGRKeyAlbumMotion)
        && SGMotionAppleMusicOn() && !SGRReduceMotion()
        && !NSProcessInfo.processInfo.isLowPowerModeEnabled;
}

@interface SGRAnimatedCoverOverlay : UIView
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, copy) NSString *uri;
// Counts the clips asked for, so a fetch a newer ask overtook is told from the newest.
@property (nonatomic) NSUInteger ask;
// The cover always shows the playing track (the mini player), so a track change looks the
// new clip up at once; a row's cover only has the old clip taken off.
@property (nonatomic) BOOL follows;
- (void)showFile:(NSURL *)file;
- (void)stop;
@end

@implementation SGRAnimatedCoverOverlay {
    AVPlayerLayer *_layer;
    id _endObserver;
    AVPlayerItem *_item;   // held while its status is observed, so the KVO pair stays ordered
    BOOL _watchingItem;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    // Hidden until a clip verified for the playing track is on it: the still cover under
    // it shows meanwhile, never another song's video.
    self.hidden = YES;
    _layer = [AVPlayerLayer layer];
    _layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [self.layer addSublayer:_layer];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_layer.frame, self.bounds)) _layer.frame = self.bounds;
    CGFloat radius = self.superview.layer.cornerRadius;
    if (isfinite(radius) && self.layer.cornerRadius != radius) self.layer.cornerRadius = radius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    // Off screen pauses rather than decoding for nobody; back on screen it resumes.
    if (self.window && _item.status != AVPlayerItemStatusFailed) [_player play];
    else [_player pause];
}

- (void)showFile:(NSURL *)file {
    [self stop];
    if (!file) return;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:file];
    if (!item) return;
    _item = item;
    [item addObserver:self forKeyPath:@"status" options:0 context:NULL];
    _watchingItem = YES;
    _player = [AVPlayer playerWithPlayerItem:item];
    _player.muted = YES;
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    _layer.player = _player;
    self.hidden = NO;
    __weak AVPlayer *weakPlayer = _player;
    __weak SGRAnimatedCoverOverlay *weakSelf = self;
    _endObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:item queue:nil
                usingBlock:^(NSNotification *note) {
                    AVPlayerItem *ended = note.object;
                    CMTime duration = ended.duration;
                    // A zero, indefinite or invalid duration seeked to zero and
                    // played again ends at once and loops tight; the still cover
                    // is the right picture for a clip with no length.
                    if (!CMTIME_IS_VALID(duration) || CMTIME_IS_INDEFINITE(duration)
                        || !isfinite(CMTimeGetSeconds(duration)) || CMTimeGetSeconds(duration) <= 0) {
                        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf stop]; });
                        return;
                    }
                    [weakPlayer seekToTime:kCMTimeZero];
                    [weakPlayer play];
                }];
    if (item.status == AVPlayerItemStatusFailed) { [self stop]; return; }
    if (self.window) [_player play];
}

// A clip that fails to load (a truncated cache file, a codec the phone lacks) takes
// the overlay off rather than leaving a black or frozen cover over the still one.
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (object != _item || ![keyPath isEqualToString:@"status"]) return;
    if (((AVPlayerItem *)object).status != AVPlayerItemStatusFailed) return;
    __weak SGRAnimatedCoverOverlay *weakSelf = self;
    AVPlayerItem *failed = object;
    dispatch_async(dispatch_get_main_queue(), ^{
        SGRAnimatedCoverOverlay *strong = weakSelf;
        if (strong && strong->_item == failed) [strong stop];
    });
}

- (void)stop {
    if (_endObserver) [NSNotificationCenter.defaultCenter removeObserver:_endObserver];
    _endObserver = nil;
    if (_watchingItem && _item) [_item removeObserver:self forKeyPath:@"status"];
    _watchingItem = NO;
    _item = nil;
    [_player pause];
    _player = nil;
    _layer.player = nil;
    self.hidden = YES;
}

- (void)dealloc {
    [self stop];
}

@end

static char kAnimatedCoverKey;

// Every cover with a clip on it or asked for, held weakly, so a track change takes the last
// track's clip off all of them at once. Layout alone noticed too late: the mini player's
// cover kept the old song's video for seconds after a skip (device, 2026-12-15), and a fetch
// for the old track landing in that window still matched the overlay's URI and showed.
static NSHashTable<UIView *> *sg_covers;

static void animateCover(UIView *cover, BOOL follows);

@interface SGRAnimatedCoverWatch : NSObject <SGPlayerStateObserver>
@end

@implementation SGRAnimatedCoverWatch

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *uri = SGURIString(state.track.URI);
    for (UIView *cover in sg_covers.allObjects) {
        SGRAnimatedCoverOverlay *overlay = objc_getAssociatedObject(cover, &kAnimatedCoverKey);
        if (!overlay || [overlay.uri isEqualToString:uri]) continue;
        // Another song now: its clip and any fetch still out for it are dead. The still
        // cover shows until the new track's own clip is verified.
        overlay.ask++;
        overlay.uri = nil;
        [overlay stop];
        if (overlay.follows) animateCover(cover, YES);
    }
}

@end

static void watchCovers(void) {
    static SGRAnimatedCoverWatch *watch;   // the observers are held weakly
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_covers = [NSHashTable weakObjectsHashTable];
        watch = [SGRAnimatedCoverWatch new];
        SGAddPlayerStateObserver(watch);
    });
}

static void animateCover(UIView *cover, BOOL follows) {
    if (!cover) return;
    watchCovers();
    SGRAnimatedCoverOverlay *overlay = objc_getAssociatedObject(cover, &kAnimatedCoverKey);
    SGShownTrack *shown = SGShownTrackNow();
    if (!SGRAnimatedCoversEverywhereOn() || !shown.current || !shown.uri) {
        [overlay stop];
        [overlay removeFromSuperview];
        objc_setAssociatedObject(cover, &kAnimatedCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sg_covers removeObject:cover];
        return;
    }
    if (!overlay) {
        overlay = [SGRAnimatedCoverOverlay new];
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(cover, &kAnimatedCoverKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    overlay.follows = follows;
    [sg_covers addObject:cover];
    if (isfinite(cover.bounds.size.width) && isfinite(cover.bounds.size.height)
        && !CGRectEqualToRect(overlay.frame, cover.bounds)) overlay.frame = cover.bounds;
    if (overlay.superview != cover) [cover addSubview:overlay];
    if ([overlay.uri isEqualToString:shown.uri]) return;
    overlay.uri = shown.uri;
    NSUInteger ask = ++overlay.ask;
    [overlay stop];
    NSString *uri = shown.uri;
    __weak SGRAnimatedCoverOverlay *weakOverlay = overlay;
    // Small: the closest stream at or above a row cover's pixels, never the full-screen clip.
    CGFloat coverWidth = isfinite(cover.bounds.size.width) ? cover.bounds.size.width : 48;
    CGFloat pixels = MAX(coverWidth, 48) * UIScreen.mainScreen.scale;
    SGMotionClipFor(uri, shown.canvasURL, shown.artist, shown.album, SGMotionSquare, pixels,
                    ^(NSURL *file, NSString *source) {
                        // Always hop: on a cache hit this can run synchronously,
                        // inside the layout pass that asked, and showFile builds a
                        // player and unhides the overlay there. One runloop later
                        // the ask is re-verified whole.
                        dispatch_async(dispatch_get_main_queue(), ^{
                            SGRAnimatedCoverOverlay *strong = weakOverlay;
                            // Verified for the track playing now, not only the one asked for:
                            // a skip since the ask makes this another song's video.
                            SGShownTrack *now = SGShownTrackNow();
                            if (strong && strong.ask == ask && [strong.uri isEqualToString:uri]
                                && now.current && [now.uri isEqualToString:uri])
                                [strong showFile:file];
                        });
                    });
}

void SGRAnimateCover(UIView *cover) {
    animateCover(cover, NO);
}

void SGRAnimateCoverFollowing(UIView *cover) {
    animateCover(cover, YES);
}

void SGRStopAnimatedCover(UIView *cover) {
    if (!cover) return;
    SGRAnimatedCoverOverlay *overlay = objc_getAssociatedObject(cover, &kAnimatedCoverKey);
    overlay.ask++;
    overlay.uri = nil;
    [overlay stop];
    [overlay removeFromSuperview];
    objc_setAssociatedObject(cover, &kAnimatedCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [sg_covers removeObject:cover];
}
