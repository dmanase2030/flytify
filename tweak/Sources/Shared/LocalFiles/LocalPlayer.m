// LocalPlayer.h says what this is. One page: import from Files, the library list, and a player bar.
// Files are copied into Application Support/Vitrine/Local files (Documents is scanned by Spotify for
// its own local files, and shown in Files; these are the player's own copies). Metadata and covers
// are read once per file off the main thread and cached in a plist beside them, keyed by file name,
// so reopening the page is instant and a corrupt file is marked once instead of retried forever.
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "LocalPlayer.h"

static UIColor *pink(void) { return [UIColor colorWithRed:1.0 green:0.36 blue:0.54 alpha:1.0]; } // #ff5c8a
static BOOL reduceMotion(void) { return UIAccessibilityIsReduceMotionEnabled(); }

static NSString *timeText(NSTimeInterval seconds) {
    if (!isfinite(seconds) || seconds < 0) seconds = 0;
    NSInteger total = (NSInteger)llround(seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

#pragma mark - store

@interface SGLocalTrack : NSObject
@property (nonatomic, copy) NSString *fileName;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) unsigned long long size;
@property (nonatomic) NSTimeInterval added;
@property (nonatomic) BOOL unreadable;
@property (nonatomic, strong) UIImage *cover;
- (NSURL *)url;
@end

static NSString *storeDirectory(void) {
    static NSString *directory;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        directory = [support stringByAppendingPathComponent:@"Vitrine/Local files"];
        [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return directory;
}

@implementation SGLocalTrack
- (NSURL *)url { return [NSURL fileURLWithPath:[storeDirectory() stringByAppendingPathComponent:self.fileName]]; }
@end

static NSString *cachePath(void) { return [storeDirectory() stringByAppendingPathComponent:@"library.plist"]; }
static NSString *coverPath(NSString *fileName) {
    return [[storeDirectory() stringByAppendingPathComponent:@"Covers"]
        stringByAppendingPathComponent:[fileName.stringByDeletingPathExtension stringByAppendingPathExtension:@"jpg"]];
}

static BOOL isAudioName(NSString *name) {
    static NSSet *extensions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        extensions = [NSSet setWithArray:@[@"mp3", @"m4a", @"m4b", @"aac", @"wav", @"aiff", @"aif", @"caf", @"flac", @"ogg", @"opus"]];
    });
    return [extensions containsObject:name.pathExtension.lowercaseString];
}

// Reads one file's tags; nil fields fall back to the file name. Runs off the main thread.
static void readMetadata(SGLocalTrack *track) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:track.url options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
    NSTimeInterval duration = CMTimeGetSeconds(asset.duration);
    track.duration = isfinite(duration) && duration > 0 ? duration : 0;
    track.unreadable = !asset.playable && track.duration <= 0;
    for (AVMetadataItem *item in asset.commonMetadata) {
        NSString *value = [item.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if ([item.commonKey isEqualToString:AVMetadataCommonKeyTitle] && value.length) track.title = value;
        else if ([item.commonKey isEqualToString:AVMetadataCommonKeyArtist] && value.length) track.artist = value;
        else if ([item.commonKey isEqualToString:AVMetadataCommonKeyAlbumName] && value.length) track.album = value;
        else if ([item.commonKey isEqualToString:AVMetadataCommonKeyArtwork] && item.dataValue.length) {
            UIImage *image = [UIImage imageWithData:item.dataValue];
            if (image) {
                // Downscale once: rows and the player bar never need the full embedded picture.
                CGFloat side = 240;
                UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 1);
                [image drawInRect:CGRectMake(0, 0, side, side)];
                track.cover = UIGraphicsGetImageFromCurrentImageContext();
                UIGraphicsEndImageContext();
                NSString *path = coverPath(track.fileName);
                [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
                                        withIntermediateDirectories:YES attributes:nil error:nil];
                [UIImageJPEGRepresentation(track.cover, 0.85) writeToFile:path atomically:YES];
            }
        }
    }
    if (!track.title.length) track.title = track.fileName.stringByDeletingPathExtension;
}

// The cache plist is only as trustworthy as the last write of it: every field is checked for
// the type it should be, and numbers must be finite, before any of it reaches a track. A field
// of the wrong shape reads as absent and marks the cache for a clean rewrite.
static NSString *cacheString(id value, BOOL *dirty) {
    if ([value isKindOfClass:NSString.class]) return value;
    if (value) *dirty = YES;
    return nil;
}

static NSTimeInterval cacheSeconds(id value, BOOL *dirty) {
    if ([value isKindOfClass:NSNumber.class]) {
        double seconds = [(NSNumber *)value doubleValue];
        if (isfinite(seconds)) return seconds;
    }
    if (value) *dirty = YES;
    return 0;
}

static BOOL cacheBool(id value, BOOL *dirty) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value boolValue];
    if (value) *dirty = YES;
    return NO;
}

static void saveCache(NSArray<SGLocalTrack *> *tracks) {
    NSMutableDictionary *cache = [NSMutableDictionary dictionary];
    for (SGLocalTrack *track in tracks) {
        if (!track.fileName.length) continue;
        cache[track.fileName] = @{
            @"title": [track.title isKindOfClass:NSString.class] ? track.title : @"",
            @"artist": [track.artist isKindOfClass:NSString.class] ? track.artist : @"",
            @"album": [track.album isKindOfClass:NSString.class] ? track.album : @"",
            @"duration": @(isfinite(track.duration) ? track.duration : 0),
            @"added": @(isfinite(track.added) ? track.added : 0),
            @"unreadable": @(track.unreadable),
        };
    }
    [cache writeToFile:cachePath() atomically:YES];
}

// The library as it stands on disk; files new since the cache was written get their tags read on a
// background queue, then `done` runs on the main thread with the finished list.
static void loadLibrary(void (^done)(NSArray<SGLocalTrack *> *tracks)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *files = NSFileManager.defaultManager;
        id rawCache = [NSDictionary dictionaryWithContentsOfFile:cachePath()];
        NSDictionary *cache = [rawCache isKindOfClass:NSDictionary.class] ? rawCache : @{};
        NSMutableArray<SGLocalTrack *> *tracks = [NSMutableArray array];
        BOOL dirty = NO;
        for (NSString *name in [files contentsOfDirectoryAtPath:storeDirectory() error:nil]) {
            if (!isAudioName(name)) continue;
            NSString *path = [storeDirectory() stringByAppendingPathComponent:name];
            NSDictionary *attrs = [files attributesOfItemAtPath:path error:nil];
            SGLocalTrack *track = [SGLocalTrack new];
            track.fileName = name;
            track.size = [attrs[NSFileSize] isKindOfClass:NSNumber.class]
                ? [attrs[NSFileSize] unsignedLongLongValue] : 0;
            id knownValue = cache[name];
            NSDictionary *known = [knownValue isKindOfClass:NSDictionary.class] ? knownValue : nil;
            if (knownValue && !known) dirty = YES;
            if (known) {
                track.title = cacheString(known[@"title"], &dirty);
                track.artist = cacheString(known[@"artist"], &dirty);
                track.album = cacheString(known[@"album"], &dirty);
                track.duration = cacheSeconds(known[@"duration"], &dirty);
                track.added = cacheSeconds(known[@"added"], &dirty);
                track.unreadable = cacheBool(known[@"unreadable"], &dirty);
                if (!track.title.length) track.title = name.stringByDeletingPathExtension;
            } else {
                track.added = [attrs[NSFileCreationDate] timeIntervalSince1970] ?: NSDate.date.timeIntervalSince1970;
                readMetadata(track);
                dirty = YES;
            }
            NSString *cover = coverPath(name);
            if ([files fileExistsAtPath:cover]) track.cover = [UIImage imageWithContentsOfFile:cover];
            [tracks addObject:track];
        }
        if (dirty) saveCache(tracks);
        dispatch_async(dispatch_get_main_queue(), ^{ done(tracks); });
    });
}

#pragma mark - player engine

// One engine for the app's life, so music keeps playing after the page is left, and the lock screen
// controls it. Spotify shares the app's audio session, so starting a local file activates the
// session (Spotify pauses on the interruption where it can) and an interruption back pauses local.
@interface SGLocalEngine : NSObject
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, copy) NSArray<SGLocalTrack *> *queue;
@property (nonatomic) NSInteger index;
@property (nonatomic) BOOL shuffle;
@property (nonatomic) NSInteger repeatMode; // 0 off, 1 all, 2 one
@property (nonatomic) BOOL active; // local is the thing playing (or paused by the user)
@property (nonatomic, copy) void (^changed)(void);
+ (instancetype)shared;
- (SGLocalTrack *)current;
- (BOOL)playing;
- (void)playQueue:(NSArray<SGLocalTrack *> *)queue at:(NSInteger)index;
- (void)toggle;
- (void)next;
- (void)previous;
- (void)seekTo:(NSTimeInterval)seconds;
@end

@implementation SGLocalEngine {
    id _timeObserver;
    BOOL _remoteReady;
}

+ (instancetype)shared {
    static SGLocalEngine *engine;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ engine = [SGLocalEngine new]; });
    return engine;
}

- (SGLocalTrack *)current {
    return self.index >= 0 && self.index < (NSInteger)self.queue.count ? self.queue[self.index] : nil;
}

- (BOOL)playing { return self.player.rate > 0; }

- (void)notify { if (self.changed) self.changed(); }

- (void)prepareSessionAndRemote {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (![session.category isEqualToString:AVAudioSessionCategoryPlayback])
        [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:nil];
    [session setActive:YES error:nil];
    if (_remoteReady) return;
    _remoteReady = YES;
    MPRemoteCommandCenter *center = MPRemoteCommandCenter.sharedCommandCenter;
    __weak SGLocalEngine *weakSelf = self;
    [center.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active || !weakSelf.current) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf.player play];
        [weakSelf updateNowPlaying];
        [weakSelf notify];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf.player pause];
        [weakSelf updateNowPlaying];
        [weakSelf notify];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active || !weakSelf.current) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf toggle];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf next];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf previous];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        if (!weakSelf.active) return MPRemoteCommandHandlerStatusCommandFailed;
        [weakSelf seekTo:((MPChangePlaybackPositionCommandEvent *)event).positionTime];
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    // queue:nil, then hop: the posting thread must never wait on main (AGENTS.md).
    [NSNotificationCenter.defaultCenter addObserverForName:AVAudioSessionInterruptionNotification
        object:nil queue:nil usingBlock:^(NSNotification *note) {
            if ([note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] != AVAudioSessionInterruptionTypeBegan) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([weakSelf playing]) {
                    [weakSelf.player pause];
                    [weakSelf updateNowPlaying];
                    [weakSelf notify];
                }
            });
        }];
}

- (void)updateNowPlaying {
    SGLocalTrack *track = self.current;
    if (!track) {
        MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = [track.title isKindOfClass:NSString.class] ? track.title : @"";
    info[MPMediaItemPropertyArtist] = track.artist.length ? track.artist : @"Local file";
    if (track.album.length) info[MPMediaItemPropertyAlbumTitle] = track.album;
    // A NaN here (an indefinite current time, a duration that never landed) is not a value
    // MediaPlayer accepts; every number that goes in is finite and non-negative first.
    NSTimeInterval duration = isfinite(track.duration) && track.duration > 0 ? track.duration : 0;
    NSTimeInterval elapsed = CMTimeGetSeconds(self.player.currentTime);
    if (!isfinite(elapsed) || elapsed < 0) elapsed = 0;
    float rate = self.player.rate;
    if (!isfinite(rate)) rate = 0;
    info[MPMediaItemPropertyPlaybackDuration] = @(duration);
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(elapsed);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(rate);
    if (track.cover && track.cover.size.width > 0 && track.cover.size.height > 0) {
        info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithBoundsSize:track.cover.size
            requestHandler:^UIImage *(CGSize size) { return track.cover; }];
    }
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = info;
}

- (void)startCurrent {
    SGLocalTrack *track = self.current;
    if (!track) return;
    [self prepareSessionAndRemote];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:track.url];
    if (!self.player) {
        self.player = [AVPlayer playerWithPlayerItem:item];
        __weak SGLocalEngine *weakSelf = self;
        _timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2)
            queue:dispatch_get_main_queue() usingBlock:^(CMTime time) { [weakSelf notify]; }];
        // On the main queue: itemEnded:/itemFailed: touch the player, the queue and the page,
        // and AVFoundation posts these from its own threads. The engine lives for the app's
        // life, so the observer tokens are kept by the center and never removed, as before.
        [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { [weakSelf itemEnded:note]; }];
        [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemFailedToPlayToEndTimeNotification
            object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { [weakSelf itemFailed:note]; }];
    } else {
        [self.player replaceCurrentItemWithPlayerItem:item];
    }
    self.active = YES;
    [self.player play];
    [self updateNowPlaying];
    [self notify];
}

- (void)playQueue:(NSArray<SGLocalTrack *> *)queue at:(NSInteger)index {
    if (!queue.count || index < 0 || index >= (NSInteger)queue.count) return;
    if (queue == self.queue && index == self.index && self.current) {
        [self toggle];
        return;
    }
    self.queue = queue;
    self.index = index;
    [self startCurrent];
}

- (void)toggle {
    if (!self.current) return;
    [self prepareSessionAndRemote];
    if ([self playing]) [self.player pause];
    else [self.player play];
    self.active = YES;
    [self updateNowPlaying];
    [self notify];
}

- (NSInteger)step:(NSInteger)delta wrap:(BOOL)wrap {
    NSInteger count = (NSInteger)self.queue.count;
    if (!count) return -1;
    if (self.shuffle && count > 1) {
        NSInteger pick = self.index;
        while (pick == self.index) pick = arc4random_uniform((uint32_t)count);
        return pick;
    }
    NSInteger next = self.index + delta;
    if (next < 0) return wrap ? count - 1 : 0;
    if (next >= count) return wrap ? 0 : -1;
    return next;
}

- (void)next {
    NSInteger next = [self step:1 wrap:YES];
    if (next < 0) return;
    self.index = next;
    [self startCurrent];
}

- (void)previous {
    if (CMTimeGetSeconds(self.player.currentTime) > 3) {
        [self seekTo:0];
        return;
    }
    NSInteger previous = [self step:-1 wrap:YES];
    if (previous < 0) return;
    self.index = previous;
    [self startCurrent];
}

- (void)seekTo:(NSTimeInterval)seconds {
    // MAX(0, NaN) is NaN, and a NaN CMTime is invalid; a non-finite seek goes nowhere.
    if (!isfinite(seconds)) return;
    [self.player seekToTime:CMTimeMakeWithSeconds(MAX(0, seconds), 600)
        toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    [self updateNowPlaying];
    [self notify];
}

- (void)itemEnded:(NSNotification *)note {
    if (note.object != self.player.currentItem) return;
    if (self.repeatMode == 2) {
        [self seekTo:0];
        [self.player play];
        [self updateNowPlaying];
        [self notify];
        return;
    }
    if (!SGFlag(SGKeyLocalPlayerAutoplayNext, YES) && self.repeatMode == 0) {
        [self updateNowPlaying];
        [self notify];
        return;
    }
    NSInteger next = [self step:1 wrap:self.repeatMode == 1];
    if (next < 0) {
        [self updateNowPlaying];
        [self notify];
        return;
    }
    self.index = next;
    [self startCurrent];
}

- (void)itemFailed:(NSNotification *)note {
    if (note.object != self.player.currentItem) return;
    SGLog(@"local player: %@ failed to play", self.current.fileName);
    [self notify];
}

@end

#pragma mark - page

// The minimal equalizer: three thin bars beside the title, never on the cover art.
@interface SGLocalEqChip : UIView
@property (nonatomic) BOOL animating;
@end

@implementation SGLocalEqChip {
    CALayer *_bars[3];
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 16, 14)])) {
        self.userInteractionEnabled = NO;
        for (int i = 0; i < 3; i++) {
            _bars[i] = [CALayer layer];
            _bars[i].backgroundColor = pink().CGColor;
            _bars[i].cornerRadius = 1.25;
            [self.layer addSublayer:_bars[i]];
        }
    }
    return self;
}
- (void)setAnimating:(BOOL)animating {
    _animating = animating;
    CGFloat heights[3] = {5, 10, 7};
    for (int i = 0; i < 3; i++) {
        [_bars[i] removeAllAnimations];
        _bars[i].frame = CGRectMake(1.5 + i * 5, 14 - 2 - heights[i], 2.5, heights[i]);
        if (animating && !reduceMotion()) {
            CABasicAnimation *bounce = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
            bounce.fromValue = @0.35;
            bounce.toValue = @1;
            bounce.duration = 0.45 + i * 0.13;
            bounce.autoreverses = YES;
            bounce.repeatCount = HUGE_VALF;
            bounce.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            _bars[i].anchorPoint = CGPointMake(0.5, 1);
            [_bars[i] addAnimation:bounce forKey:@"eq"];
        }
    }
}
@end

@interface SGLocalCell : UITableViewCell
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) SGLocalEqChip *chip;
@end

@implementation SGLocalCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        UIView *card = [UIView new];
        card.tag = 41;
        card.backgroundColor = [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0 alpha:1];
        card.layer.cornerRadius = 14;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        card.userInteractionEnabled = NO;
        [self.contentView insertSubview:card atIndex:0];
        _coverView = [UIImageView new];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.layer.cornerRadius = 9;
        _coverView.layer.cornerCurve = kCACornerCurveContinuous;
        _coverView.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        _coverView.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
        [self.contentView addSubview:_coverView];
        _chip = [SGLocalEqChip new];
        _chip.hidden = YES;
        [self.contentView addSubview:_chip];
        _titleLabel = [UILabel new];
        _titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _titleLabel.textColor = UIColor.whiteColor;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [UILabel new];
        _subtitleLabel.font = [UIFont systemFontOfSize:13];
        _subtitleLabel.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitleLabel];
        _metaLabel = [UILabel new];
        _metaLabel.font = [UIFont systemFontOfSize:12];
        _metaLabel.textColor = [UIColor colorWithWhite:1 alpha:0.4];
        _metaLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_metaLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = MIN(1.4, MAX(0.8, [NSUserDefaults.standardUserDefaults integerForKey:@"spotifyglass.redesign.rowSize"] ?: 110) / 100.0);
    BOOL cards = [NSUserDefaults.standardUserDefaults objectForKey:@"spotifyglass.redesign.modMenuRows"] == nil
        || [NSUserDefaults.standardUserDefaults boolForKey:@"spotifyglass.redesign.modMenuRows"];
    UIView *card = [self.contentView viewWithTag:41];
    card.hidden = !cards;
    card.frame = CGRectInset(self.contentView.bounds, 12, 3);
    CGFloat side = 52 * scale;
    CGFloat x = cards ? 24 : 16;
    self.coverView.frame = CGRectMake(x, (self.contentView.bounds.size.height - side) / 2, side, side);
    CGFloat textX = CGRectGetMaxX(self.coverView.frame) + 12;
    CGFloat metaWidth = 52;
    CGFloat textWidth = self.contentView.bounds.size.width - textX - metaWidth - (cards ? 24 : 16);
    self.titleLabel.font = [UIFont systemFontOfSize:16 * scale weight:UIFontWeightSemibold];
    self.subtitleLabel.font = [UIFont systemFontOfSize:13 * scale];
    CGFloat titleHeight = ceil(self.titleLabel.font.lineHeight);
    CGFloat subHeight = ceil(self.subtitleLabel.font.lineHeight);
    CGFloat top = (self.contentView.bounds.size.height - titleHeight - subHeight) / 2;
    self.titleLabel.frame = CGRectMake(textX, top, textWidth, titleHeight);
    CGFloat titleTextWidth = self.titleLabel.text.length
        ? [self.titleLabel.text sizeWithAttributes:@{NSFontAttributeName: self.titleLabel.font}].width : 0;
    self.chip.frame = CGRectMake(textX + MIN(titleTextWidth, MAX(0, textWidth - 24)) + 8,
                                 top + (titleHeight - 14) / 2, 16, 14);
    self.subtitleLabel.frame = CGRectMake(textX, top + titleHeight, textWidth, subHeight);
    self.metaLabel.frame = CGRectMake(self.contentView.bounds.size.width - metaWidth - (cards ? 24 : 16),
                                      (self.contentView.bounds.size.height - 16) / 2, metaWidth, 16);
}
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    if (reduceMotion()) return;
    [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0
        options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.contentView.transform = highlighted ? CGAffineTransformMakeScale(0.98, 0.98) : CGAffineTransformIdentity;
        } completion:nil];
}
@end

@interface SGLocalPage : SGPage <UIDocumentPickerDelegate, UISearchBarDelegate>
@property (nonatomic, strong) NSArray<SGLocalTrack *> *all;
@property (nonatomic, strong) NSArray<SGLocalTrack *> *shown;
@property (nonatomic, strong) UISearchBar *search;
@property (nonatomic, strong) UISegmentedControl *sort;
@property (nonatomic, strong) UILabel *storage;
@property (nonatomic, strong) UIView *bar;
@property (nonatomic, strong) UIImageView *barCover;
@property (nonatomic, strong) UILabel *barTitle;
@property (nonatomic, strong) UILabel *barArtist;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UISlider *scrubber;
@property (nonatomic, strong) UILabel *elapsed;
@property (nonatomic, strong) UILabel *remaining;
@property (nonatomic) BOOL scrubbing;
@end

static UIButton *barButton(NSString *symbol, CGFloat size, id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold]]
        forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

@implementation SGLocalPage

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) self.title = @"Local files";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = UIColor.blackColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain
        target:self action:@selector(importTapped)];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 150)];
    _search = [[UISearchBar alloc] initWithFrame:CGRectMake(8, 4, header.bounds.size.width - 16, 48)];
    _search.placeholder = @"Search local files";
    _search.delegate = self;
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_search];
    _sort = [[UISegmentedControl alloc] initWithItems:@[@"Title", @"Artist", @"Recent"]];
    SGStyleSegmented(_sort);
    _sort.frame = CGRectMake(16, 56, header.bounds.size.width - 32, 32);
    _sort.selectedSegmentIndex = 0;
    _sort.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_sort addTarget:self action:@selector(refilter) forControlEvents:UIControlEventValueChanged];
    [header addSubview:_sort];
    _storage = [[UILabel alloc] initWithFrame:CGRectMake(16, 92, header.bounds.size.width - 32, 20)];
    _storage.font = [UIFont systemFontOfSize:12];
    _storage.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    _storage.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_storage];
    UILabel *note = [[UILabel alloc] initWithFrame:CGRectMake(16, 92, header.bounds.size.width - 32, 20)];
    note.text = @"Music files you own, imported from Files. Nothing is downloaded.";
    note.font = [UIFont systemFontOfSize:12];
    note.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    note.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    note.hidden = YES;
    UILabel *autoplayLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 116, header.bounds.size.width - 90, 24)];
    autoplayLabel.text = @"Play next song automatically";
    autoplayLabel.font = [UIFont systemFontOfSize:14];
    autoplayLabel.textColor = UIColor.whiteColor;
    autoplayLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:autoplayLabel];
    UISwitch *autoplay = [UISwitch new];
    autoplay.frame = CGRectMake(header.bounds.size.width - 67, 112, 51, 31);
    autoplay.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    autoplay.onTintColor = pink();
    autoplay.on = SGFlag(SGKeyLocalPlayerAutoplayNext, YES);
    [autoplay addTarget:self action:@selector(autoplayChanged:) forControlEvents:UIControlEventValueChanged];
    [header addSubview:autoplay];
    self.tableView.tableHeaderView = header;
    [self buildBar];
    __weak SGLocalPage *weakSelf = self;
    SGLocalEngine.shared.changed = ^{ [weakSelf refreshBar]; [weakSelf.tableView reloadData]; };
    [self reload];
}

- (void)buildBar {
    _bar = [UIView new];
    _bar.backgroundColor = [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0 alpha:0.98];
    _bar.layer.cornerRadius = 18;
    _bar.layer.cornerCurve = kCACornerCurveContinuous;
    _bar.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    _bar.layer.borderWidth = 1;
    _bar.translatesAutoresizingMaskIntoConstraints = NO;
    _barCover = [UIImageView new];
    _barCover.contentMode = UIViewContentModeScaleAspectFill;
    _barCover.clipsToBounds = YES;
    _barCover.layer.cornerRadius = 8;
    _barCover.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _barCover.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
    _barTitle = [UILabel new];
    _barTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _barTitle.textColor = UIColor.whiteColor;
    _barTitle.lineBreakMode = NSLineBreakByTruncatingTail;
    _barArtist = [UILabel new];
    _barArtist.font = [UIFont systemFontOfSize:12];
    _barArtist.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _barArtist.lineBreakMode = NSLineBreakByTruncatingTail;
    _elapsed = [UILabel new];
    _remaining = [UILabel new];
    for (UILabel *label in @[_elapsed, _remaining]) {
        label.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
        label.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    }
    _remaining.textAlignment = NSTextAlignmentRight;
    _scrubber = [UISlider new];
    _scrubber.minimumTrackTintColor = pink();
    _scrubber.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.2];
    [_scrubber addTarget:self action:@selector(scrubBegan) forControlEvents:UIControlEventTouchDown];
    [_scrubber addTarget:self action:@selector(scrubEnded) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    _playButton = barButton(@"play.fill", 26, self, @selector(playTapped));
    UIButton *previous = barButton(@"backward.fill", 20, self, @selector(previousTapped));
    UIButton *next = barButton(@"forward.fill", 20, self, @selector(nextTapped));
    _shuffleButton = barButton(@"shuffle", 16, self, @selector(shuffleTapped));
    _repeatButton = barButton(@"repeat", 16, self, @selector(repeatTapped));
    for (UIView *view in @[_barCover, _barTitle, _barArtist, _elapsed, _remaining, _scrubber,
                           _playButton, previous, next, _shuffleButton, _repeatButton]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [_bar addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [_barCover.leadingAnchor constraintEqualToAnchor:_bar.leadingAnchor constant:12],
        [_barCover.topAnchor constraintEqualToAnchor:_bar.topAnchor constant:10],
        [_barCover.widthAnchor constraintEqualToConstant:44],
        [_barCover.heightAnchor constraintEqualToConstant:44],
        [_barTitle.leadingAnchor constraintEqualToAnchor:_barCover.trailingAnchor constant:10],
        [_barTitle.topAnchor constraintEqualToAnchor:_bar.topAnchor constant:12],
        [_barTitle.trailingAnchor constraintLessThanOrEqualToAnchor:_shuffleButton.leadingAnchor constant:-8],
        [_barArtist.leadingAnchor constraintEqualToAnchor:_barTitle.leadingAnchor],
        [_barArtist.topAnchor constraintEqualToAnchor:_barTitle.bottomAnchor constant:1],
        [_barArtist.trailingAnchor constraintLessThanOrEqualToAnchor:_shuffleButton.leadingAnchor constant:-8],
        [_shuffleButton.trailingAnchor constraintEqualToAnchor:_repeatButton.leadingAnchor constant:-4],
        [_repeatButton.trailingAnchor constraintEqualToAnchor:_bar.trailingAnchor constant:-8],
        [_shuffleButton.centerYAnchor constraintEqualToAnchor:_barCover.centerYAnchor],
        [_repeatButton.centerYAnchor constraintEqualToAnchor:_barCover.centerYAnchor],
        [_shuffleButton.widthAnchor constraintEqualToConstant:40],
        [_repeatButton.widthAnchor constraintEqualToConstant:40],
        [_elapsed.leadingAnchor constraintEqualToAnchor:_bar.leadingAnchor constant:12],
        [_elapsed.topAnchor constraintEqualToAnchor:_barCover.bottomAnchor constant:6],
        [_elapsed.widthAnchor constraintEqualToConstant:40],
        [_remaining.trailingAnchor constraintEqualToAnchor:_bar.trailingAnchor constant:-12],
        [_remaining.topAnchor constraintEqualToAnchor:_elapsed.topAnchor],
        [_remaining.widthAnchor constraintEqualToConstant:40],
        [_scrubber.leadingAnchor constraintEqualToAnchor:_elapsed.trailingAnchor constant:4],
        [_scrubber.trailingAnchor constraintEqualToAnchor:_remaining.leadingAnchor constant:-4],
        [_scrubber.centerYAnchor constraintEqualToAnchor:_elapsed.centerYAnchor],
        [previous.centerXAnchor constraintEqualToAnchor:_bar.centerXAnchor constant:-64],
        [_playButton.centerXAnchor constraintEqualToAnchor:_bar.centerXAnchor],
        [next.centerXAnchor constraintEqualToAnchor:_bar.centerXAnchor constant:64],
        [previous.topAnchor constraintEqualToAnchor:_elapsed.bottomAnchor constant:2],
        [_playButton.topAnchor constraintEqualToAnchor:_elapsed.bottomAnchor constant:2],
        [next.topAnchor constraintEqualToAnchor:_elapsed.bottomAnchor constant:2],
        [previous.widthAnchor constraintEqualToConstant:48],
        [_playButton.widthAnchor constraintEqualToConstant:56],
        [next.widthAnchor constraintEqualToConstant:48],
        [_playButton.bottomAnchor constraintEqualToAnchor:_bar.bottomAnchor constant:-8],
    ]];
    _bar.hidden = YES;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UIView *host = self.navigationController.view ?: self.view;
    if (_bar.superview != host) {
        [_bar removeFromSuperview];
        [host addSubview:_bar];
        [NSLayoutConstraint activateConstraints:@[
            [_bar.leadingAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.leadingAnchor constant:12],
            [_bar.trailingAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.trailingAnchor constant:-12],
            [_bar.bottomAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.bottomAnchor constant:-8],
        ]];
    }
    [host bringSubviewToFront:_bar];
    [self refreshBar];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_bar removeFromSuperview];
}

- (void)reload {
    __weak SGLocalPage *weakSelf = self;
    loadLibrary(^(NSArray<SGLocalTrack *> *tracks) {
        weakSelf.all = tracks;
        unsigned long long bytes = 0;
        for (SGLocalTrack *track in tracks) {
            NSString *path = [storeDirectory() stringByAppendingPathComponent:track.fileName ?: @""];
            bytes += [[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFileSize] unsignedLongLongValue];
        }
        NSString *size = [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
        weakSelf.storage.text = [NSString stringWithFormat:@"%@ \u00b7 %lu file%@ \u00b7 imported from Files, nothing downloaded",
                                 size, (unsigned long)tracks.count, tracks.count == 1 ? @"" : @"s"];
        [weakSelf refilter];
    });
}

- (void)refilter {
    NSString *query = _search.text.lowercaseString;
    NSMutableArray<SGLocalTrack *> *list = [NSMutableArray array];
    for (SGLocalTrack *track in self.all ?: @[]) {
        if (!query.length ||
            [track.title.lowercaseString containsString:query] ||
            [track.artist.lowercaseString containsString:query] ||
            [track.album.lowercaseString containsString:query])
            [list addObject:track];
    }
    NSInteger sort = _sort.selectedSegmentIndex;
    [list sortUsingComparator:^NSComparisonResult(SGLocalTrack *a, SGLocalTrack *b) {
        if (sort == 2) {
            NSTimeInterval addedA = isfinite(a.added) ? a.added : 0;
            NSTimeInterval addedB = isfinite(b.added) ? b.added : 0;
            if (addedA == addedB) return NSOrderedSame;
            return addedA > addedB ? NSOrderedAscending : NSOrderedDescending;
        }
        NSString *left = sort == 1 ? (a.artist.length ? a.artist : a.title) : a.title;
        NSString *right = sort == 1 ? (b.artist.length ? b.artist : b.title) : b.title;
        return [(left ?: @"") localizedCaseInsensitiveCompare:right ?: @""];
    }];
    self.shown = list;
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText { [self refilter]; }

#pragma mark import

- (void)importTapped {
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObject:UTTypeAudio];
    for (NSString *ext in @[@"mp3", @"m4a", @"aac", @"wav", @"flac", @"ogg", @"opus"]) {
        UTType *type = [UTType typeWithFilenameExtension:ext];
        if (type && ![types containsObject:type]) [types addObject:type];
    }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:types asCopy:YES];
    picker.allowsMultipleSelection = YES;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    __weak SGLocalPage *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *files = NSFileManager.defaultManager;
        NSInteger added = 0, skipped = 0, failed = 0;
        for (NSURL *url in urls) {
            BOOL scoped = [url startAccessingSecurityScopedResource];
            NSString *name = url.lastPathComponent;
            if (!isAudioName(name)) { skipped++; if (scoped) [url stopAccessingSecurityScopedResource]; continue; }
            unsigned long long size = [[files attributesOfItemAtPath:url.path error:nil][NSFileSize] unsignedLongLongValue];
            NSString *dest = [storeDirectory() stringByAppendingPathComponent:name];
            if ([files fileExistsAtPath:dest]) {
                unsigned long long there = [[files attributesOfItemAtPath:dest error:nil][NSFileSize] unsignedLongLongValue];
                if (there == size) { skipped++; if (scoped) [url stopAccessingSecurityScopedResource]; continue; }
                NSString *base = name.stringByDeletingPathExtension, *ext = name.pathExtension;
                for (NSInteger n = 2; [files fileExistsAtPath:dest]; n++)
                    dest = [storeDirectory() stringByAppendingPathComponent:
                        [NSString stringWithFormat:@"%@ %ld.%@", base, (long)n, ext]];
            }
            NSError *error = nil;
            if ([files copyItemAtPath:url.path toPath:dest error:&error]) added++;
            else { failed++; SGLog(@"local player: import of %@ failed: %@", name, error.localizedDescription); }
            if (scoped) [url stopAccessingSecurityScopedResource];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf reload];
            NSString *message = [NSString stringWithFormat:@"%ld added%@%@",
                (long)added,
                skipped ? [NSString stringWithFormat:@", %ld already here", (long)skipped] : @"",
                failed ? [NSString stringWithFormat:@", %ld could not be copied", (long)failed] : @""];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Local files"
                message:message preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
        });
    });
}

#pragma mark table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return MAX(1, (NSInteger)self.shown.count);
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    CGFloat scale = MIN(1.4, MAX(0.8, [NSUserDefaults.standardUserDefaults integerForKey:@"spotifyglass.redesign.rowSize"] ?: 110) / 100.0);
    return self.shown.count ? 68 * scale : 180;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    // A stale index path (the list shrank under a reload) reads as the empty state, not a crash.
    if (!self.shown.count || path.row < 0 || path.row >= (NSInteger)self.shown.count) {
        UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"empty"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"empty"];
        SGMarkModCell(cell);
        cell.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UIListContentConfiguration *content = [UIListContentConfiguration cellConfiguration];
        content.image = [UIImage systemImageNamed:@"folder.badge.plus"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightRegular]];
        content.imageProperties.tintColor = pink();
        content.text = self.all.count ? @"Nothing matches" : @"No local files yet";
        content.textProperties.color = UIColor.whiteColor;
        content.textProperties.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        content.secondaryText = self.all.count ? @"Try another search."
            : @"Tap + and pick music files you own from the Files app. They are copied in and play here, offline, with lock screen controls.";
        content.secondaryTextProperties.color = [UIColor colorWithWhite:1 alpha:0.6];
        content.secondaryTextProperties.font = [UIFont systemFontOfSize:13];
        cell.contentConfiguration = content;
        return cell;
    }
    SGLocalCell *cell = [table dequeueReusableCellWithIdentifier:@"track"]
        ?: [[SGLocalCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"track"];
    SGLocalTrack *track = self.shown[path.row];
    SGLocalEngine *engine = SGLocalEngine.shared;
    BOOL current = engine.current && [engine.current.fileName isEqualToString:track.fileName];
    cell.coverView.image = track.cover ?: [UIImage systemImageNamed:@"music.note"];
    cell.coverView.contentMode = track.cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    cell.titleLabel.text = track.title;
    cell.titleLabel.textColor = current ? pink() : UIColor.whiteColor;
    NSMutableArray *parts = [NSMutableArray array];
    if (track.artist.length) [parts addObject:track.artist];
    if (track.album.length) [parts addObject:track.album];
    if (track.unreadable) [parts addObject:@"Could not read this file"];
    cell.subtitleLabel.text = parts.count ? [parts componentsJoinedByString:@" · "] : @"Local file";
    cell.metaLabel.text = track.duration > 0 ? timeText(track.duration)
        : [NSByteCountFormatter stringFromByteCount:(long long)track.size countStyle:NSByteCountFormatterCountStyleFile];
    cell.chip.hidden = !current;
    cell.chip.animating = current && engine.playing;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.row < 0 || path.row >= (NSInteger)self.shown.count) return;
    SGLocalTrack *track = self.shown[path.row];
    if (track.unreadable) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could not play"
            message:@"This file could not be read. It may be corrupt, or a format iOS does not play."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [SGLocalEngine.shared playQueue:self.shown at:path.row];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (path.row < 0 || path.row >= (NSInteger)self.shown.count) return nil;
    // The track is captured now, not re-read by row in the handler: the list can shrink or
    // re-sort between the swipe starting and the action running.
    SGLocalTrack *track = self.shown[path.row];
    __weak SGLocalPage *weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
        title:@"Delete" handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            if (!weakSelf) { done(NO); return; }
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Delete this file?"
                message:[NSString stringWithFormat:@"%@ will be removed from Local files. The original in Files is not touched.", track.title]
                preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                handler:^(UIAlertAction *a) { done(NO); }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive
                handler:^(UIAlertAction *a) {
                    // The page can be gone by now; without it there is no list to keep in
                    // step, and saving a nil-derived cache would wipe every track's tags.
                    if (!weakSelf) { done(NO); return; }
                    [NSFileManager.defaultManager removeItemAtURL:track.url error:nil];
                    [NSFileManager.defaultManager removeItemAtPath:coverPath(track.fileName) error:nil];
                    NSMutableArray *all = [weakSelf.all mutableCopy] ?: [NSMutableArray array];
                    [all removeObject:track];
                    weakSelf.all = all;
                    saveCache(all);
                    [weakSelf refilter];
                    done(YES);
                }]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
        }];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

#pragma mark bar actions

- (void)refreshBar {
    SGLocalEngine *engine = SGLocalEngine.shared;
    SGLocalTrack *track = engine.current;
    _bar.hidden = !track;
    if (!track) return;
    _barCover.image = track.cover ?: [UIImage systemImageNamed:@"music.note"];
    _barCover.contentMode = track.cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _barTitle.text = track.title;
    _barArtist.text = track.artist.length ? track.artist : @"Local file";
    [_playButton setImage:[UIImage systemImageNamed:engine.playing ? @"pause.fill" : @"play.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightSemibold]]
        forState:UIControlStateNormal];
    _shuffleButton.tintColor = engine.shuffle ? pink() : [UIColor colorWithWhite:1 alpha:0.6];
    _repeatButton.tintColor = engine.repeatMode ? pink() : [UIColor colorWithWhite:1 alpha:0.6];
    [_repeatButton setImage:[UIImage systemImageNamed:engine.repeatMode == 2 ? @"repeat.1" : @"repeat"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]]
        forState:UIControlStateNormal];
    NSTimeInterval now = CMTimeGetSeconds(engine.player.currentTime);
    if (!isfinite(now)) now = 0;
    _elapsed.text = timeText(now);
    _remaining.text = [@"-" stringByAppendingString:timeText(MAX(0, track.duration - now))];
    if (!_scrubbing) {
        _scrubber.maximumValue = MAX(1, (float)track.duration);
        _scrubber.value = (float)now;
    }
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 150, 0);
}

- (void)autoplayChanged:(UISwitch *)toggle { SGSetEnabled(SGKeyLocalPlayerAutoplayNext, toggle.on); }
- (void)playTapped { [SGLocalEngine.shared toggle]; }
- (void)nextTapped { [SGLocalEngine.shared next]; }
- (void)previousTapped { [SGLocalEngine.shared previous]; }
- (void)shuffleTapped {
    SGLocalEngine.shared.shuffle = !SGLocalEngine.shared.shuffle;
    [self refreshBar];
}
- (void)repeatTapped {
    SGLocalEngine.shared.repeatMode = (SGLocalEngine.shared.repeatMode + 1) % 3;
    [self refreshBar];
}
- (void)scrubBegan { _scrubbing = YES; }
- (void)scrubEnded {
    _scrubbing = NO;
    [SGLocalEngine.shared seekTo:_scrubber.value];
}

@end

UIViewController *SGLocalFilesPage(void) {
    return [SGLocalPage new];
}
