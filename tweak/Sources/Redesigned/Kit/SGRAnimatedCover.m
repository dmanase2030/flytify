#import "Core/SGCore.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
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
- (void)showFile:(NSURL *)file;
- (void)stop;
@end

@implementation SGRAnimatedCoverOverlay {
    AVPlayerLayer *_layer;
    id _endObserver;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    _layer = [AVPlayerLayer layer];
    _layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [self.layer addSublayer:_layer];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _layer.frame = self.bounds;
    self.layer.cornerRadius = self.superview.layer.cornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    // Off screen pauses rather than decoding for nobody; back on screen it resumes.
    if (self.window) [_player play];
    else [_player pause];
}

- (void)showFile:(NSURL *)file {
    [self stop];
    if (!file) return;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:file];
    _player = [AVPlayer playerWithPlayerItem:item];
    _player.muted = YES;
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    _layer.player = _player;
    __weak AVPlayer *weakPlayer = _player;
    _endObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:item queue:nil
                usingBlock:^(NSNotification *note) {
                    [weakPlayer seekToTime:kCMTimeZero];
                    [weakPlayer play];
                }];
    if (self.window) [_player play];
}

- (void)stop {
    if (_endObserver) [NSNotificationCenter.defaultCenter removeObserver:_endObserver];
    _endObserver = nil;
    [_player pause];
    _player = nil;
    _layer.player = nil;
}

- (void)dealloc {
    [self stop];
}

@end

static char kAnimatedCoverKey;

void SGRAnimateCover(UIView *cover) {
    if (!cover) return;
    SGRAnimatedCoverOverlay *overlay = objc_getAssociatedObject(cover, &kAnimatedCoverKey);
    SGShownTrack *shown = SGShownTrackNow();
    if (!SGRAnimatedCoversEverywhereOn() || !shown.current || !shown.uri) {
        [overlay stop];
        [overlay removeFromSuperview];
        objc_setAssociatedObject(cover, &kAnimatedCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!overlay) {
        overlay = [SGRAnimatedCoverOverlay new];
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(cover, &kAnimatedCoverKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    overlay.frame = cover.bounds;
    if (overlay.superview != cover) [cover addSubview:overlay];
    if ([overlay.uri isEqualToString:shown.uri]) return;
    overlay.uri = shown.uri;
    [overlay stop];
    NSString *uri = shown.uri;
    __weak SGRAnimatedCoverOverlay *weakOverlay = overlay;
    // Small: the closest stream at or above a row cover's pixels, never the full-screen clip.
    CGFloat pixels = MAX(cover.bounds.size.width, 48) * UIScreen.mainScreen.scale;
    SGMotionClipFor(uri, shown.canvasURL, shown.artist, shown.album, SGMotionSquare, pixels,
                    ^(NSURL *file, NSString *source) {
                        SGRAnimatedCoverOverlay *strong = weakOverlay;
                        if (strong && [strong.uri isEqualToString:uri]) [strong showFile:file];
                    });
}

void SGRStopAnimatedCover(UIView *cover) {
    if (!cover) return;
    SGRAnimatedCoverOverlay *overlay = objc_getAssociatedObject(cover, &kAnimatedCoverKey);
    [overlay stop];
    [overlay removeFromSuperview];
    objc_setAssociatedObject(cover, &kAnimatedCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
