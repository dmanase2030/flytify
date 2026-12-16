// Artwork at the size it is drawn (SGRArtwork.h).
#import "Core/SGCore.h"
#import "SGRArtwork.h"
#import "SGRTokens.h"
#import <CoreImage/CoreImage.h>
#import <objc/message.h>
#import <objc/runtime.h>

static char kSourceKey, kUpgradedKey;

NSInteger SGRArtworkQuality(void) { return MIN(2, MAX(0, SGInt(SGRKeyCoverQuality, 1))); }
NSInteger SGRArtworkStyle(void) { return MIN(4, MAX(0, SGInt(SGRKeyCoverStyle, 0))); }

void SGRApplyCoverStyle(UIView *cover, CGFloat baseRadius) {
    if (!cover) return;
    CGFloat side = MIN(cover.bounds.size.width, cover.bounds.size.height);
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

static NSCache<NSString *, UIImage *> *cache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_cache = [NSCache new];
        sg_cache.countLimit = 120;
        sg_failed = [NSMutableSet set];
    });
    return sg_cache;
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

// The picture an object names through a plain getter, or in its ivars.
static NSString *imageIDNamedBy(id object) {
    if (!object) return nil;
    for (NSString *name in @[@"imageURL", @"artworkURL", @"imageUrl", @"url", @"imageID", @"imageId",
                             @"imageUrlString", @"artworkUrl", @"coverURL", @"thumbnailURL", @"uri"]) {
        SEL selector = NSSelectorFromString(name);
        if (![object respondsToSelector:selector]) continue;
        id value = nil;
        @try {
            value = ((id (*)(id, SEL))objc_msgSend)(object, selector);
        } @catch (__unused NSException *exception) {
        }
        NSString *found = imageIDInValue(value);
        if (found) return found;
    }
    return imageIDInIvars(object);
}

// The picture the artwork view is showing, named by it or by the component holding it:
// the Encore image view, its holder, and a few ancestors up to the cell's root. A model
// object one of them carries is asked the same way, one level deep.
static NSString *imageIDForSource(UIImageView *source) {
    UIView *view = source;
    for (NSInteger level = 0; view && level < 8; level++, view = view.superview) {
        NSString *found = imageIDNamedBy(view);
        if (found) return found;
        for (NSString *name in @[@"model", @"viewModel", @"component", @"artwork", @"image"]) {
            SEL selector = NSSelectorFromString(name);
            if (![view respondsToSelector:selector]) continue;
            id value = nil;
            @try {
                value = ((id (*)(id, SEL))objc_msgSend)(view, selector);
            } @catch (__unused NSException *exception) {
            }
            if (!value || value == view || [value isKindOfClass:UIImage.class]) continue;
            found = imageIDInValue(value) ?: imageIDNamedBy(value);
            if (found) return found;
        }
    }
    return nil;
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
        session = [NSURLSession sessionWithConfiguration:configuration];
    });
    return session;
}

// Whether `target` is still waiting on `source`'s picture.
static BOOL stillWanted(UIImageView *target, UIImage *sourceImage) {
    return objc_getAssociatedObject(target, &kSourceKey) == sourceImage;
}

static void show(UIImageView *target, UIImage *image, UIImage *sourceImage) {
    if (!image || !stillWanted(target, sourceImage)) return;
    objc_setAssociatedObject(target, &kUpgradedKey, sourceImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (target.image == image) return;
    [UIView transitionWithView:target duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ target.image = image; } completion:nil];
}

// The bitmap upscaled to the pixels it will be drawn at, Lanczos with a light unsharp
// mask: no new detail, but edges instead of blocks. Off the main thread, cached by the
// source bitmap, and only where the source is smaller than the drawing size.
static void upscale(UIImage *sourceImage, CGFloat pixels, UIImageView *target) {
    NSString *key = [NSString stringWithFormat:@"up:%p:%.0f", sourceImage, pixels];
    UIImage *cached = [cache() objectForKey:key];
    if (cached) {
        show(target, cached, sourceImage);
        return;
    }
    __weak UIImageView *weakTarget = target;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CIImage *input = [CIImage imageWithCGImage:sourceImage.CGImage];
        CGFloat scale = pixels / MAX(1, sourceImage.size.width * sourceImage.scale);
        UIImage *made = nil;
        if (input && scale > 1.05) {
            CIFilter *lanczos = [CIFilter filterWithName:@"CILanczosScaleTransform"];
            [lanczos setValue:input forKey:kCIInputImageKey];
            [lanczos setValue:@(scale) forKey:kCIInputScaleKey];
            [lanczos setValue:@1 forKey:kCIInputAspectRatioKey];
            CIImage *scaled = lanczos.outputImage;
            CIFilter *sharpen = [CIFilter filterWithName:@"CIUnsharpMask"];
            [sharpen setValue:scaled forKey:kCIInputImageKey];
            [sharpen setValue:@2.2 forKey:kCIInputRadiusKey];
            [sharpen setValue:@0.55 forKey:kCIInputIntensityKey];
            CIImage *output = sharpen.outputImage ?: scaled;
            static CIContext *context;
            static dispatch_once_t once;
            dispatch_once(&once, ^{ context = [CIContext contextWithOptions:nil]; });
            CGImageRef rendered = [context createCGImage:output fromRect:output.extent];
            if (rendered) {
                made = [UIImage imageWithCGImage:rendered
                                           scale:UIScreen.mainScreen.scale
                                     orientation:sourceImage.imageOrientation];
                CGImageRelease(rendered);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (made) [cache() setObject:made forKey:key];
            if (weakTarget) show(weakTarget, made, sourceImage);
        });
    });
}

static void fetch(NSString *identifier, UIImage *sourceImage, CGFloat pixels, UIImageView *target, BOOL largest) {
    NSString *wanted = largest ? largestID(identifier) : identifier;
    UIImage *cached = [cache() objectForKey:wanted];
    if (cached) {
        show(target, cached, sourceImage);
        return;
    }
    if ([sg_failed containsObject:wanted]) {
        if (largest && ![wanted isEqualToString:identifier]) fetch(identifier, sourceImage, pixels, target, NO);
        else upscale(sourceImage, pixels, target);
        return;
    }
    NSURL *url = [NSURL URLWithString:[@"https://i.scdn.co/image/" stringByAppendingString:wanted]];
    __weak UIImageView *weakTarget = target;
    [[artworkSession() dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class]
            ? ((NSHTTPURLResponse *)response).statusCode : 0;
        UIImage *image = data.length && status == 200 ? [UIImage imageWithData:data] : nil;
        image = image.imageByPreparingForDisplay ?: image;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *strongTarget = weakTarget;
            if (!image) {
                [sg_failed addObject:wanted];
                SGLog(@"redesign kit: artwork %@ not fetched (%ld), falling back", wanted, (long)status);
                if (!strongTarget || !stillWanted(strongTarget, sourceImage)) return;
                if (largest && ![wanted isEqualToString:identifier]) fetch(identifier, sourceImage, pixels, strongTarget, NO);
                else upscale(sourceImage, pixels, strongTarget);
                return;
            }
            [cache() setObject:image forKey:wanted];
            static BOOL logged;
            if (!logged) {
                logged = YES;
                SGLog(@"redesign kit: artwork upgraded to %.0fx%.0f from %@",
                      image.size.width * image.scale, image.size.height * image.scale, wanted);
            }
            if (strongTarget) show(strongTarget, image, sourceImage);
        });
    }] resume];
}

#pragma mark - the entry points

BOOL SGRArtworkUpgradedFor(UIImageView *target, UIImageView *source) {
    return target && source && source.image
        && objc_getAssociatedObject(target, &kUpgradedKey) == source.image;
}

void SGRUpgradeArtwork(UIImageView *source, UIImageView *target, CGFloat points) {
    if (!source || !target || !source.image || points < 1) return;
    UIImage *sourceImage = source.image;
    if (SGRArtworkUpgradedFor(target, source)) return;
    objc_setAssociatedObject(target, &kSourceKey, sourceImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(target, &kUpgradedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (target.image != sourceImage) target.image = sourceImage;
    CGFloat scale = target.window.screen.scale ?: UIScreen.mainScreen.scale;
    target.layer.contentsScale = scale;
    target.layer.magnificationFilter = kCAFilterLinear;
    target.layer.minificationFilter = kCAFilterTrilinear;
    CGFloat pixels = points * scale;
    // Already at or past the drawing size: nothing to upgrade, unless Max quality
    // asks for the largest copy regardless. Standard only rescues a bitmap that is
    // clearly too small for where it is drawn, saving the data.
    CGFloat enough = SGRArtworkQuality() == 0 ? 0.55 : SGRArtworkQuality() == 2 ? 99 : 0.9;
    if (sourceImage.size.width * sourceImage.scale >= pixels * enough) {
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
    if (!view || !view.image) return;
    CGFloat side = MAX(view.bounds.size.width, view.bounds.size.height);
    if (side < 24) return;
    // Already showing the upgraded copy of this very bitmap.
    if (objc_getAssociatedObject(view, &kUpgradedKey) == view.image) return;
    SGRUpgradeArtwork(view, view, side * MAX(1, SGRRowCoverScale()));
}
