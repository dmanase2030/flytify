// Artwork at the size it is drawn (SGRArtwork.h).
#import "Core/SGCore.h"
#import "SGRArtwork.h"
#import "SGRTokens.h"
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <objc/message.h>
#import <objc/runtime.h>

static char kSourceKey, kUpgradedKey, kImageIDKey;

// Every entry point that touches views, associated state or the sets below runs on the
// main thread; one called off it is bounced there rather than racing the layout pass
// that also calls in. (The BOOL query is the exception: it only reads associated
// objects, and an async answer would be no answer.)
static BOOL onMain(void) { return NSThread.isMainThread; }

NSInteger SGRArtworkQualityValue(void) { return MIN(2, MAX(0, SGInt(SGRKeyCoverQuality, 1))); }
NSInteger SGRArtworkStyle(void) { return MIN(4, MAX(0, SGInt(SGRKeyCoverStyle, 0))); }

void SGRApplyCoverStyle(UIView *cover, CGFloat baseRadius) {
    if (!cover) return;
    if (!onMain()) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRApplyCoverStyle(cover, baseRadius); });
        return;
    }
    if (!isfinite(baseRadius)) baseRadius = 0;
    baseRadius = MAX(0, baseRadius);
    CGFloat side = MIN(cover.bounds.size.width, cover.bounds.size.height);
    if (!isfinite(side)) side = 0;
    BOOL wasCircle = side > 1 && cover.layer.cornerRadius >= side / 2 - 0.5;
    CGFloat radius = baseRadius;
    BOOL border = SGInt(SGRKeyCoverBorder, 0) != 0;
    BOOL shadow = SGInt(SGRKeyCoverShadow, 0) != 0;
    switch (SGRArtworkStyle()) {
        case 1: radius = 0; break;
        case 2: radius = side > 1 ? side / 2 : baseRadius; break;
        case 3: radius = baseRadius + 4; border = YES; shadow = YES; break;
        case 4: radius = wasCircle && side > 1 ? side / 2 : baseRadius / 2; border = NO; shadow = NO; break;
        default: if (wasCircle && side > 1) radius = side / 2; break;
    }
    // Never past a circle, never negative or NaN: a radius the layer cannot represent
    // is a rendering fault on some iOS versions, not a look.
    if (!isfinite(radius)) radius = 0;
    radius = MIN(MAX(0, radius), side > 1 ? side / 2 : 512);
    CALayer *layer = cover.layer;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    layer.borderWidth = border ? 1 : 0;
    layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    layer.shadowColor = UIColor.blackColor.CGColor;
    layer.shadowOpacity = shadow ? 0.35 : 0;
    layer.shadowRadius = shadow ? 6 : 0;
    layer.shadowOffset = shadow ? CGSizeMake(0, 2) : CGSizeZero;
    // A shadow needs the layer unclipped; a circle needs the clip. Circle wins.
    BOOL clip = !(shadow && SGRArtworkStyle() != 2);
    if (layer.masksToBounds != clip) layer.masksToBounds = clip;
    if ([cover isKindOfClass:UIImageView.class]) ((UIImageView *)cover).clipsToBounds = clip;
}

// Fetched and upscaled copies, by picture id or by the source bitmap they came from.
static NSCache<NSString *, UIImage *> *sg_cache;
static NSMutableSet<NSString *> *sg_failed;
// Keys with work already running, so a hundred rows showing one cover start one fetch
// (or one upscale), not a hundred. Main thread only, like sg_failed: every access is
// in an entry point bounced to main or in a completion dispatched back to it.
static NSMutableSet<NSString *> *sg_inFlight;

static NSUInteger imageCost(UIImage *image) {
    CGFloat pixels = image.size.width * image.scale * image.size.height * image.scale;
    return isfinite(pixels) && pixels > 0 ? (NSUInteger)(pixels * 4) : 0;
}

static NSCache<NSString *, UIImage *> *cache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_cache = [NSCache new];
        sg_cache.countLimit = 80;
        // Bytes, not just count: 120 decoded 640px covers is ~200 MB standing, which
        // scrolling a long list fills -- a jetsam kill that reads as a scroll crash.
        // 48 MB keeps a screenful of rows and the heroes; NSCache evicts under pressure.
        sg_cache.totalCostLimit = 48 * 1024 * 1024;
        sg_failed = [NSMutableSet set];
        sg_inFlight = [NSMutableSet set];
    });
    return sg_cache;
}

void SGRArtworkClearCache(void) {
    NSCache<NSString *, UIImage *> *memory = cache();
    [memory removeAllObjects];
    [sg_failed removeAllObjects];
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
                                                         inDomains:NSUserDomainMask].firstObject;
    NSURL *disk = [caches URLByAppendingPathComponent:@"spotifyglass-artwork"];
    [NSFileManager.defaultManager removeItemAtURL:disk error:nil];
    SGLog(@"artwork: cache cleared");
}

#pragma mark - naming the picture

// A Spotify image id in a string: spotify:image:<id>, an i.scdn.co URL ending in it, or
// the bare 40 hex digits. nil for anything else.
static NSString *imageIDInString(NSString *string) {
    if (![string isKindOfClass:NSString.class] || !string.length) return nil;
    NSString *candidate = string;
    if ([candidate hasPrefix:@"spotify:image:"]) candidate = [candidate substringFromIndex:14];
    else if ([candidate containsString:@"i.scdn.co/image/"]) candidate = candidate.lastPathComponent;
    candidate = [candidate componentsSeparatedByString:@"?"].firstObject;
    if (candidate.length != 40) return nil;
    static NSCharacterSet *hex;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    });
    if ([candidate rangeOfCharacterFromSet:hex.invertedSet].location != NSNotFound) return nil;
    return candidate.lowercaseString;
}

static NSString *imageIDInValue(id value) {
    if ([value isKindOfClass:NSString.class]) return imageIDInString(value);
    if ([value isKindOfClass:NSURL.class]) return imageIDInString(((NSURL *)value).absoluteString);
    return nil;
}

// The string and URL ivars an object carries, read only where the ivar is declared as
// one of those classes: a Swift stored property can sit in an ivar slot as a struct, and
// reading that as an object would be a crash, not a lookup.
static NSString *imageIDInIvars(id object) {
    for (Class cls = object_getClass(object); cls && cls != NSObject.class && cls != UIView.class;
         cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        NSString *found = nil;
        for (unsigned int i = 0; i < count && !found; i++) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (!type || (strcmp(type, "@\"NSString\"") && strcmp(type, "@\"NSURL\""))) continue;
            @try {
                found = imageIDInValue(object_getIvar(object, ivars[i]));
            } @catch (__unused NSException *exception) {
            }
        }
        free(ivars);
        if (found) return found;
    }
    return nil;
}

// A plain no-argument getter's object return, or nil. The return type is checked
// before the send: a same-named method returning a struct, a number or a BOOL (a
// Swift computed property, a `url` that is really a flag) read through an id cast is
// a crash or a wild pointer, not a lookup. Only an object return (@...) is sent.
static id objectFromGetter(id object, SEL selector) {
    if (!object || ![object respondsToSelector:selector]) return nil;
    Method method = class_getInstanceMethod(object_getClass(object), selector);
    if (!method || method_getNumberOfArguments(method) != 2) return nil;
    char *type = method_copyReturnType(method);
    BOOL objectReturn = type && type[0] == '@';
    free(type);
    if (!objectReturn) return nil;
    @try {
        return ((id (*)(id, SEL))objc_msgSend)(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// The picture an object names through a plain getter, or in its ivars.
static NSString *imageIDNamedBy(id object) {
    if (!object) return nil;
    for (NSString *name in @[@"imageURL", @"artworkURL", @"imageUrl", @"url", @"imageID", @"imageId",
                             @"imageUrlString", @"artworkUrl", @"coverURL", @"thumbnailURL", @"uri"]) {
        NSString *found = imageIDInValue(objectFromGetter(object, NSSelectorFromString(name)));
        if (found) return found;
    }
    return imageIDInIvars(object);
}

// The picture the artwork view is showing, named by it or by the component holding it:
// the Encore image view, its holder, and a few ancestors up to the cell's root. A model
// object one of them carries is asked the same way, one level deep.
static NSString *imageIDForSource(UIImageView *source) {
    // Cached on the bitmap itself, negative answers included: the walk below asks up
    // to eight ancestors and their models through runtime lookups, and rows ask it on
    // every layout. The same bitmap is the same picture, so its name (or its lack of
    // one) does not change while it lives.
    UIImage *bitmap = source.image;
    if (!bitmap) return nil;
    id remembered = objc_getAssociatedObject(bitmap, &kImageIDKey);
    if (remembered) return [remembered isKindOfClass:NSString.class] ? remembered : nil;
    NSString *result = nil;
    UIView *view = source;
    for (NSInteger level = 0; view && level < 8; level++, view = view.superview) {
        NSString *found = imageIDNamedBy(view);
        if (found) { result = found; break; }
        for (NSString *name in @[@"model", @"viewModel", @"component", @"artwork", @"image"]) {
            id value = objectFromGetter(view, NSSelectorFromString(name));
            if (!value || value == view || [value isKindOfClass:UIImage.class]) continue;
            found = imageIDInValue(value) ?: imageIDNamedBy(value);
            if (found) { result = found; break; }
        }
        if (result) break;
    }
    objc_setAssociatedObject(bitmap, &kImageIDKey, result ?: NSNull.null,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

// The largest size prefix Spotify serves for the picture's family; the picture's own
// last 24 digits stay. Families not named here keep the size they were loaded at, which
// is still fetched rather than copied where it is larger than the bitmap on screen.
static NSString *largestID(NSString *identifier) {
    NSDictionary<NSString *, NSString *> *largest = @{
        @"ab67616d": @"ab67616d0000b273",   // album and track covers, 640
        @"ab676161": @"ab6761610000f178",   // artist pictures, 640
        @"ab67706c": @"ab67706c0000bebb",   // playlist covers, 640
    };
    NSString *prefix = largest[[identifier substringToIndex:8]];
    return prefix ? [prefix stringByAppendingString:[identifier substringFromIndex:16]] : identifier;
}

#pragma mark - fetching and upscaling

static NSURLSession *artworkSession(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.defaultSessionConfiguration;
        // An image id is the picture's own digest, so a stored answer never goes stale.
        NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
                                                             inDomains:NSUserDomainMask].firstObject;
        configuration.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:0
                                                               diskCapacity:32 * 1024 * 1024
                                                               directoryURL:[caches URLByAppendingPathComponent:@"spotifyglass-artwork"]];
        configuration.requestCachePolicy = NSURLRequestReturnCacheDataElseLoad;
        configuration.timeoutIntervalForRequest = 20;
        // A scroll starts a fetch per new cover; six at once decoding 640px images is
        // memory and CPU the scroll feels. Four still fills rows ahead of the finger.
        configuration.HTTPMaximumConnectionsPerHost = 4;
        session = [NSURLSession sessionWithConfiguration:configuration];
    });
    return session;
}

// Whether `target` is still waiting on `source`'s picture: recorded as waiting on
// it, and still actually showing it. The second half matters on reuse -- Spotify may
// have put another cover in the view without going through us, and landing the old
// upgrade over it is the wrong-cover flash.
static BOOL stillWanted(UIImageView *target, UIImage *sourceImage) {
    return target && sourceImage
        && objc_getAssociatedObject(target, &kSourceKey) == sourceImage
        && target.image == sourceImage;
}

// `direct` is the synchronous cached path, usually inside a layout pass: the image is
// set plainly there, because starting a transition animation from layoutSubviews is
// how a layout loop (and a flickering row) starts. Async answers still crossfade.
static void show(UIImageView *target, UIImage *image, UIImage *sourceImage, BOOL direct) {
    if (!image || !stillWanted(target, sourceImage)) return;
    objc_setAssociatedObject(target, &kUpgradedKey, sourceImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (target.image == image) return;
    if (direct || !target.window) {
        // Offscreen (scrolled past while fetching): set plainly. A crossfade animation
        // per row landing during a scroll is render work for a row nobody sees.
        target.image = image;
        return;
    }
    [UIView transitionWithView:target duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ target.image = image; } completion:nil];
}

// Terminal failure: mark the target upgraded-from-this-bitmap so layout stops asking
// for the same fetch/upscale on every pass. Only where it is still waiting on it --
// a reused target's new picture must not inherit the latch.
static void latchFailed(UIImageView *target, UIImage *sourceImage) {
    if (stillWanted(target, sourceImage))
        objc_setAssociatedObject(target, &kUpgradedKey, sourceImage,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Drawing size in pixels, sane: finite, at least 1, never past 2048 (the largest
// copy Spotify serves is 640; past that is memory spent on blur).
static CGFloat sanePixels(CGFloat pixels) {
    if (!isfinite(pixels)) return 0;
    return MIN(2048, MAX(1, pixels));
}

// Decode at the size it will be drawn, not at 640px: a scroll fetching a cover
// per row held a full 640x640 bitmap (~1.6 MB decoded) per row in flight and
// in cache, which is the memory spike behind scroll jetsam. ImageIO makes the
// thumbnail straight from the data, so the full bitmap never exists. Bucketed
// to 128px steps so rows of a size share one cache entry; never past 640.
static UIImage *decodeAtSize(NSData *data, CGFloat pixels) {
    CGFloat bucket = MIN(640, MAX(128, ceil(pixels / 128) * 128));
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    NSDictionary *options = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(bucket),
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceShouldCacheImmediately: @YES,
    };
    CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!thumb) return nil;
    UIImage *image = [UIImage imageWithCGImage:thumb scale:UIScreen.mainScreen.scale
                                   orientation:UIImageOrientationUp];
    CGImageRelease(thumb);
    return image;
}

// The bitmap upscaled to the pixels it will be drawn at, Lanczos with a light unsharp
// mask: no new detail, but edges instead of blocks. Off the main thread, cached by the
// source bitmap, and only where the source is smaller than the drawing size.
static void upscale(UIImage *sourceImage, CGFloat pixels, UIImageView *target) {
    pixels = MIN(1024, sanePixels(pixels));
    CGFloat sourcePixels = sourceImage.size.width * sourceImage.scale;
    if (!sourceImage || !pixels || !isfinite(sourcePixels) || sourcePixels < 1
        || !sourceImage.CGImage) {
        latchFailed(target, sourceImage);
        return;
    }
    NSString *key = [NSString stringWithFormat:@"up:%p:%.0f", sourceImage, pixels];
    UIImage *cached = [cache() objectForKey:key];
    if (cached) {
        show(target, cached, sourceImage, YES);
        return;
    }
    if ([sg_inFlight containsObject:key]) return;   // already running; a later pass takes the cache
    CGFloat scale = pixels / MAX(1, sourcePixels);
    if (!isfinite(scale) || scale <= 1.05) {
        latchFailed(target, sourceImage);   // nothing to gain; do not ask again every layout
        return;
    }
    [sg_inFlight addObject:key];
    __weak UIImageView *weakTarget = target;
    // Bounded concurrency: fast scrolling starts an upscale per new row, and the global
    // queue runs them all at once -- Lanczos renders competing with the scroll itself.
    static dispatch_queue_t upscaleQueue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        upscaleQueue = dispatch_queue_create("spotifyglass.artwork-upscale", DISPATCH_QUEUE_SERIAL);
        dispatch_set_target_queue(upscaleQueue,
            dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    });
    dispatch_async(upscaleQueue, ^{
        UIImage *made = nil;
        CGImageRef bitmap = sourceImage.CGImage;
        CIImage *input = bitmap ? [CIImage imageWithCGImage:bitmap] : nil;
        if (input) {
            CIFilter *lanczos = [CIFilter filterWithName:@"CILanczosScaleTransform"];
            [lanczos setValue:input forKey:kCIInputImageKey];
            [lanczos setValue:@(scale) forKey:kCIInputScaleKey];
            [lanczos setValue:@1 forKey:kCIInputAspectRatioKey];
            CIImage *scaled = lanczos.outputImage;
            CIImage *output = scaled;
            if (scaled) {
                CIFilter *sharpen = [CIFilter filterWithName:@"CIUnsharpMask"];
                [sharpen setValue:scaled forKey:kCIInputImageKey];
                [sharpen setValue:@2.2 forKey:kCIInputRadiusKey];
                [sharpen setValue:@0.55 forKey:kCIInputIntensityKey];
                output = sharpen.outputImage ?: scaled;
            }
            CGRect extent = output ? output.extent : CGRectZero;
            if (output && !CGRectIsEmpty(extent) && isfinite(extent.size.width)
                && isfinite(extent.size.height)) {
                static CIContext *context;
                static dispatch_once_t once;
                dispatch_once(&once, ^{ context = [CIContext contextWithOptions:nil]; });
                CGImageRef rendered = context ? [context createCGImage:output fromRect:extent] : NULL;
                if (rendered) {
                    made = [UIImage imageWithCGImage:rendered
                                               scale:UIScreen.mainScreen.scale
                                         orientation:sourceImage.imageOrientation];
                    CGImageRelease(rendered);
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [sg_inFlight removeObject:key];
            if (made) [cache() setObject:made forKey:key cost:imageCost(made)];
            UIImageView *strongTarget = weakTarget;
            if (!strongTarget) return;
            if (made) show(strongTarget, made, sourceImage, NO);
            else latchFailed(strongTarget, sourceImage);
        });
    });
}

static void noteFailed(NSString *wanted) {
    // Bounded: a long scroll past unfetchable covers must not grow this forever.
    if (sg_failed.count > 512) [sg_failed removeAllObjects];
    [sg_failed addObject:wanted];
}

static void fetch(NSString *identifier, UIImage *sourceImage, CGFloat pixels, UIImageView *target, BOOL largest) {
    NSString *wanted = largest ? largestID(identifier) : identifier;
    NSString *cacheKey = [NSString stringWithFormat:@"%@@%.0f", wanted,
                          MIN(640, MAX(128, ceil(pixels / 128) * 128))];
    UIImage *cached = [cache() objectForKey:cacheKey];
    if (cached) {
        show(target, cached, sourceImage, YES);
        return;
    }
    if ([sg_failed containsObject:wanted]) {
        if (largest && ![wanted isEqualToString:identifier]) fetch(identifier, sourceImage, pixels, target, NO);
        else upscale(sourceImage, pixels, target);
        return;
    }
    NSString *flightKey = [@"fetch:" stringByAppendingString:cacheKey];
    if ([sg_inFlight containsObject:flightKey]) return;   // one fetch per picture, however many rows
    NSURL *url = [NSURL URLWithString:[@"https://i.scdn.co/image/" stringByAppendingString:wanted]];
    if (!url) {
        noteFailed(wanted);
        if (largest && ![wanted isEqualToString:identifier]) fetch(identifier, sourceImage, pixels, target, NO);
        else upscale(sourceImage, pixels, target);
        return;
    }
    [sg_inFlight addObject:flightKey];
    __weak UIImageView *weakTarget = target;
    [[artworkSession() dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class]
            ? ((NSHTTPURLResponse *)response).statusCode : 0;
        UIImage *image = data.length && status == 200 ? decodeAtSize(data, pixels) : nil;
        if (!image && data.length && status == 200) image = [UIImage imageWithData:data];
        dispatch_async(dispatch_get_main_queue(), ^{
            [sg_inFlight removeObject:flightKey];
            UIImageView *strongTarget = weakTarget;
            if (!image) {
                noteFailed(wanted);
                SGLog(@"redesign kit: artwork %@ not fetched (%ld), falling back", wanted, (long)status);
                if (!strongTarget || !stillWanted(strongTarget, sourceImage)) return;
                if (largest && ![wanted isEqualToString:identifier]) fetch(identifier, sourceImage, pixels, strongTarget, NO);
                else upscale(sourceImage, pixels, strongTarget);
                return;
            }
            [cache() setObject:image forKey:cacheKey cost:imageCost(image)];
            static BOOL logged;
            if (!logged) {
                logged = YES;
                SGLog(@"redesign kit: artwork upgraded to %.0fx%.0f from %@",
                      image.size.width * image.scale, image.size.height * image.scale, wanted);
            }
            if (strongTarget) show(strongTarget, image, sourceImage, NO);
        });
    }] resume];
}

#pragma mark - the entry points

BOOL SGRArtworkUpgradedFor(UIImageView *target, UIImageView *source) {
    return target && source && source.image
        && objc_getAssociatedObject(target, &kUpgradedKey) == source.image;
}

void SGRUpgradeArtwork(UIImageView *source, UIImageView *target, CGFloat points) {
    if (!source || !target) return;
    if (!onMain()) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRUpgradeArtwork(source, target, points); });
        return;
    }
    if (!source.image || !isfinite(points) || points < 1) return;
    points = MIN(points, 2048);
    UIImage *sourceImage = source.image;
    if (SGRArtworkUpgradedFor(target, source)) return;
    objc_setAssociatedObject(target, &kSourceKey, sourceImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(target, &kUpgradedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (target.image != sourceImage) target.image = sourceImage;
    CGFloat scale = target.window.screen.scale;
    if (!isfinite(scale) || scale < 1) scale = UIScreen.mainScreen.scale;
    if (!isfinite(scale) || scale < 1) scale = 2;
    scale = MIN(4, scale);
    if (target.layer.contentsScale != scale) target.layer.contentsScale = scale;
    if (target.layer.magnificationFilter != kCAFilterLinear)
        target.layer.magnificationFilter = kCAFilterLinear;
    if (target.layer.minificationFilter != kCAFilterTrilinear)
        target.layer.minificationFilter = kCAFilterTrilinear;
    CGFloat pixels = sanePixels(points * scale);
    if (!pixels) return;
    // Already at or past the drawing size: nothing to upgrade, unless Max quality
    // asks for the largest copy regardless. Standard only rescues a bitmap that is
    // clearly too small for where it is drawn, saving the data.
    CGFloat enough = SGRArtworkQualityValue() == 0 ? 0.55 : SGRArtworkQualityValue() == 2 ? 99 : 0.9;
    CGFloat sourcePixels = sourceImage.size.width * sourceImage.scale;
    if (isfinite(sourcePixels) && sourcePixels >= pixels * enough) {
        objc_setAssociatedObject(target, &kUpgradedKey, sourceImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSString *identifier = imageIDForSource(source);
    if (identifier) fetch(identifier, sourceImage, pixels, target, YES);
    else {
        static BOOL logged;
        if (!logged) {
            logged = YES;
            SGLog(@"redesign kit: artwork names no picture, upscaling %.0fpx bitmap for %.0fpx",
                  sourceImage.size.width * sourceImage.scale, pixels);
        }
        upscale(sourceImage, pixels, target);
    }
}

void SGRUpgradeArtworkInPlace(UIImageView *view) {
    if (!view) return;
    if (!onMain()) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRUpgradeArtworkInPlace(view); });
        return;
    }
    if (!view.image) return;
    CGFloat side = MAX(view.bounds.size.width, view.bounds.size.height);
    if (!isfinite(side) || side < 24) return;
    side = MIN(side, 2048);
    // Already showing the upgraded copy of this very bitmap.
    if (objc_getAssociatedObject(view, &kUpgradedKey) == view.image) return;
    SGRUpgradeArtwork(view, view, side * MAX(1, SGRRowCoverScale()));
}

void SGRArtworkClearState(UIImageView *view) {
    if (!view) return;
    if (!onMain()) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRArtworkClearState(view); });
        return;
    }
    objc_setAssociatedObject(view, &kSourceKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view, &kUpgradedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
