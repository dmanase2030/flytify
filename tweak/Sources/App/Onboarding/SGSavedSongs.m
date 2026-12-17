#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "SGSavedSongs.h"
#import "Shared/Player/SGLastTrack.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/ListeningStats/SGPlayLog.h"
#import "Redesigned/Home/HomePins.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>

@implementation SGSetupSong
@end

#define SGKeySetupSongs @"spotifyglass.setup.songs"
static const NSUInteger kMaxSongs = 12;

static NSString *clean(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length ? text : nil;
}

static void addSong(NSMutableArray<SGSetupSong *> *songs, NSMutableSet<NSString *> *seen,
                    NSString *title, NSString *artist, NSString *album, NSURL *artwork, UIImage *image) {
    if (songs.count >= kMaxSongs) return;
    title = clean(title);
    if (!title) return;
    artist = clean(artist) ?: @"";
    NSString *key = [[title stringByAppendingString:@"|"] stringByAppendingString:artist].lowercaseString;
    if ([seen containsObject:key]) return;
    [seen addObject:key];
    SGSetupSong *song = [SGSetupSong new];
    song.title = title;
    song.artist = artist;
    song.album = clean(album) ?: @"";
    song.artworkURL = artwork;
    song.image = image;
    [songs addObject:song];
}

static NSArray<SGSetupSong *> *sampleSongs(void) {
    static NSArray<NSArray<NSString *> *> *rows;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rows = @[@[@"No One Noticed", @"The Marías", @"Submarine"],
                 @[@"Stay Away (It's Like That)", @"TV Girl", @"The Night in Question"],
                 @[@"Just For Me", @"Kiss the Scientist", @"Just For Me - Single"],
                 @[@"Better in the Dark", @"Jordana & TV Girl", @"Summer's Over"],
                 @[@"Blue Hair", @"TV Girl", @"Death of a Party Girl"],
                 @[@"Kids", @"Current Joys", @"Kids - Single"],
                 @[@"oceanside", @"kuala", @"WAVES - EP"],
                 @[@"Louise", @"TV Girl", @"French Exit"]];
    });
    NSMutableArray<SGSetupSong *> *songs = [NSMutableArray array];
    for (NSArray<NSString *> *row in rows) {
        SGSetupSong *song = [SGSetupSong new];
        song.title = row[0];
        song.artist = row[1];
        song.album = row[2];
        song.sample = YES;
        [songs addObject:song];
    }
    return songs;
}

static void cacheSongs(NSArray<SGSetupSong *> *songs) {
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
    for (SGSetupSong *song in songs) {
        if (song.sample) continue;
        NSMutableDictionary *row = [NSMutableDictionary dictionary];
        row[@"title"] = song.title;
        row[@"artist"] = song.artist;
        row[@"album"] = song.album;
        if (song.artworkURL.absoluteString) row[@"artwork"] = song.artworkURL.absoluteString;
        [rows addObject:row];
    }
    if (rows.count) [NSUserDefaults.standardUserDefaults setObject:rows forKey:SGKeySetupSongs];
}

NSArray<SGSetupSong *> *SGSetupSongsHarvest(UIView *home) {
    NSMutableArray<SGSetupSong *> *songs = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    @try {
        // The track Spotify has now, or the last one played: the user's own, with its cover.
        SGShownTrack *shown = SGShownTrackNow();
        if (shown) addSong(songs, seen, shown.title, shown.artist, shown.album, shown.artworkURL, nil);

        // Their Home pins: saved on purpose, cover address or cover file kept on the phone.
        for (NSDictionary<NSString *, NSString *> *pin in SGRHomePins()) {
            NSString *artwork = clean(pin[@"artwork"]);
            NSString *file = clean(pin[@"artworkFile"]);
            UIImage *image = file ? [UIImage imageWithContentsOfFile:file] : nil;
            addSong(songs, seen, pin[@"title"], pin[@"subtitle"], nil,
                    artwork ? [NSURL URLWithString:artwork] : nil, image);
        }

        // Their most-played tracks from the on-phone log. The log names no artwork, so these
        // carry a placeholder cover unless a richer source above already named the song.
        SGStats *stats = SGStatsSince(SGListeningLog().plays, 0, kMaxSongs);
        for (SGStatEntry *entry in stats.tracks)
            addSong(songs, seen, entry.name, entry.detail, nil, nil, nil);

        // The last harvest, so Replay setup still shows their songs on a quiet launch.
        id cached = [NSUserDefaults.standardUserDefaults objectForKey:SGKeySetupSongs];
        if ([cached isKindOfClass:NSArray.class]) {
            for (id entry in (NSArray *)cached) {
                if (![entry isKindOfClass:NSDictionary.class]) continue;
                NSDictionary *row = entry;
                NSString *artwork = clean(row[@"artwork"]);
                addSong(songs, seen, clean(row[@"title"]), clean(row[@"artist"]), clean(row[@"album"]),
                        artwork ? [NSURL URLWithString:artwork] : nil, nil);
            }
        }
    } @catch (NSException *exception) {
        SGLog(@"onboarding: saved songs harvest threw (%@), keeping %lu", exception.name,
              (unsigned long)songs.count);
    }
    (void)home;
    if (!songs.count) return sampleSongs();
    cacheSongs(songs);
    SGLog(@"onboarding: %lu of the user's songs for setup", (unsigned long)songs.count);
    return songs;
}

#pragma mark - mosaic covers

static UIImage *downsampled(UIImage *image, CGFloat points) {
    if (!image) return nil;
    CGFloat scale = UIScreen.mainScreen.scale;
    CGFloat longest = MAX(image.size.width, image.size.height) * image.scale;
    CGFloat target = points * scale;
    if (longest <= target || longest <= 0) return image;
    CGSize size = CGSizeMake(image.size.width * target / longest, image.size.height * target / longest);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1;
    format.opaque = YES;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format]
        imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
        }];
}

// One bounded walk of the page under the setup, once, at open: the covers standing on
// Home's shelves are the user's saved and most-played, whatever their titles are. Never
// from a layout pass, never deeper or wider than the caps, every step guarded.
static void collectCovers(UIView *view, NSUInteger depth, NSUInteger *budget,
                          NSMutableArray<UIImage *> *covers, NSMutableSet<NSValue *> *seen) {
    if (!view || depth > 8 || *budget == 0 || covers.count >= 16) return;
    (*budget)--;
    @try {
        if ([view isKindOfClass:UIImageView.class]) {
            UIImageView *imageView = (UIImageView *)view;
            UIImage *image = imageView.image;
            CGSize size = imageView.bounds.size;
            if (image && size.width >= 40 && size.height >= 40 &&
                fabs(size.width - size.height) < size.width * 0.35) {
                NSValue *key = [NSValue valueWithPointer:(__bridge void *)image];
                if (![seen containsObject:key]) {
                    [seen addObject:key];
                    [covers addObject:downsampled(image, 160)];
                }
            }
        }
        for (UIView *child in view.subviews.copy)
            collectCovers(child, depth + 1, budget, covers, seen);
    } @catch (NSException *exception) {
    }
}

NSArray<UIImage *> *SGSetupMosaicCovers(UIView *home, NSArray<SGSetupSong *> *songs) {
    NSMutableArray<UIImage *> *covers = [NSMutableArray array];
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];
    for (SGSetupSong *song in songs) {
        if (song.image && covers.count < 16) [covers addObject:downsampled(song.image, 160)];
    }
    NSUInteger budget = 400;
    collectCovers(home, 0, &budget, covers, seen);
    return covers;
}

#pragma mark - one song's cover

static NSCache<NSString *, UIImage *> *coverCache(void) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.totalCostLimit = 8 * 1024 * 1024;
        cache.countLimit = 24;
    });
    return cache;
}

static UIImage *placeholderCover(SGSetupSong *song) {
    static const NSInteger tints[] = {0xFF5C8A, 0x2A0E18, 0x38BDF8, 0x8B5CF6, 0x2DD4BF, 0xFBBF24};
    NSUInteger hash = song.title.hash + song.artist.hash;
    return SGPlaceholderArtwork(SGColorRGB(tints[hash % 6]));
}

static char kCoverAskKey;

void SGSetupSongCover(SGSetupSong *song, UIImageView *view, CGFloat points) {
    if (!view) return;
    if (!song) {
        view.image = nil;
        return;
    }
    NSUInteger ask = [objc_getAssociatedObject(view, &kCoverAskKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(view, &kCoverAskKey, @(ask), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (song.image) {
        view.image = downsampled(song.image, MAX(points, 44));
        return;
    }
    view.image = placeholderCover(song);
    NSURL *url = song.artworkURL;
    if (!url) return;
    NSString *key = [NSString stringWithFormat:@"%@|%lu", url.absoluteString,
                     (unsigned long)llround(MAX(points, 44) / 64)];
    UIImage *cached = [coverCache() objectForKey:key];
    if (cached) {
        view.image = cached;
        return;
    }
    __weak UIImageView *weakView = view;
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (!data.length || error) return;
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                UIImage *image = nil;
                CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
                if (source) {
                    CGFloat pixels = MAX(points, 44) * UIScreen.mainScreen.scale;
                    NSDictionary *options = @{
                        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                        (id)kCGImageSourceThumbnailMaxPixelSize: @(pixels),
                        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                    };
                    CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
                    if (thumb) {
                        image = [UIImage imageWithCGImage:thumb];
                        CGImageRelease(thumb);
                    }
                    CFRelease(source);
                }
                if (!image) return;
                NSUInteger cost = (NSUInteger)(image.size.width * image.size.height * 4);
                [coverCache() setObject:image forKey:key cost:cost];
                dispatch_async(dispatch_get_main_queue(), ^{
                    UIImageView *target = weakView;
                    if (!target) return;
                    if ([objc_getAssociatedObject(target, &kCoverAskKey) unsignedIntegerValue] != ask) return;
                    [UIView transitionWithView:target duration:0.25
                                       options:UIViewAnimationOptionTransitionCrossDissolve
                                    animations:^{ target.image = image; } completion:nil];
                });
            });
        }];
    [task resume];
}
