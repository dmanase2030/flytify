// Pin to Home (HomePins.h): the store, the sheet reader, and the strip of big cards on Home.
#import <objc/runtime.h>
#import <objc/message.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRArtwork.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/Navigation/Links.h"
#import "Home.h"
#import "HomePins.h"

NSString *const SGRHomePinsChangedNotification = @"SGRHomePinsChanged";
static const NSUInteger kMaxPins = 12;
static const CGFloat kFooter = 64, kStripGap = 12;

#pragma mark - the store

BOOL SGRHomePinsOn(void) {
    NSNumber *stored = [NSUserDefaults.standardUserDefaults objectForKey:SGRKeyHomePinsOn];
    return stored ? stored.boolValue : YES;
}

static NSString *pinType(NSString *uri) {
    NSArray<NSString *> *parts = [uri componentsSeparatedByString:@":"];
    if (parts.count < 3 || ![parts[0] isEqualToString:@"spotify"]) return nil;
    NSString *kind = parts[1];
    // The old user playlist form: spotify:user:<name>:playlist:<id>.
    if ([kind isEqualToString:@"user"] && parts.count > 3) kind = parts[3];
    static NSSet<NSString *> *kinds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ kinds = [NSSet setWithArray:@[@"track", @"album", @"artist", @"playlist", @"episode", @"show"]]; });
    return [kinds containsObject:kind] ? kind : nil;
}

// Cached: SGRHomePinsLayout asks on every Home layout pass (i.e. while scrolling), and
// rebuilding the validated array from defaults each time is allocation churn on the
// scroll path. savePins is the only writer, so it drops the cache.
static NSArray<NSDictionary<NSString *, NSString *> *> *sg_pinsCache;

NSArray<NSDictionary<NSString *, NSString *> *> *SGRHomePins(void) {
    if (sg_pinsCache) return sg_pinsCache;
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGRKeyHomePins];
    if (![stored isKindOfClass:NSArray.class]) return sg_pinsCache = @[];
    NSMutableArray *pins = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id entry in (NSArray *)stored) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary<NSString *, NSString *> *pin = [NSMutableDictionary dictionary];
        for (NSString *key in @[@"uri", @"title", @"subtitle", @"type", @"artwork", @"artworkFile"]) {
            id value = entry[key];
            if ([value isKindOfClass:NSString.class] && [value length]) pin[key] = value;
        }
        if (!pin[@"uri"] || !pinType(pin[@"uri"]) || [seen containsObject:pin[@"uri"]]) continue;
        [seen addObject:pin[@"uri"]];
        if (!pin[@"title"]) pin[@"title"] = @"Pinned";
        if (!pin[@"type"]) pin[@"type"] = pinType(pin[@"uri"]);
        [pins addObject:[pin copy]];
        if (pins.count >= kMaxPins) break;
    }
    return sg_pinsCache = [pins copy];
}

static void savePins(NSArray<NSDictionary<NSString *, NSString *> *> *pins) {
    sg_pinsCache = nil;
    [NSUserDefaults.standardUserDefaults setObject:pins forKey:SGRKeyHomePins];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRHomePinsChangedNotification object:nil];
}

BOOL SGRHomePinIsPinned(NSString *uri) {
    if (!uri.length) return NO;
    for (NSDictionary<NSString *, NSString *> *pin in SGRHomePins())
        if ([pin[@"uri"] isEqualToString:uri]) return YES;
    return NO;
}

// A cover kept on the phone, for a pin whose artwork address the sheet never named.
static NSString *pinsFolder(void) {
    NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    NSString *folder = [[support stringByAppendingPathComponent:@"Vitrine"] stringByAppendingPathComponent:@"Pins"];
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    return folder;
}

static NSString *coverPath(NSString *uri) {
    NSString *name = [[uri componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@":/"]] componentsJoinedByString:@"-"];
    return [pinsFolder() stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"jpg"]];
}

SGRHomePinResult SGRHomePinToggle(NSString *uri, NSString *title, NSString *subtitle,
                                  NSString *artwork, UIImage *cover) {
    NSString *type = pinType(uri);
    if (!type) return SGRHomePinRefused;
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *pins = [SGRHomePins() mutableCopy];
    for (NSUInteger i = 0; i < pins.count; i++) {
        if (![pins[i][@"uri"] isEqualToString:uri]) continue;
        NSString *file = pins[i][@"artworkFile"];
        if (file.length) [NSFileManager.defaultManager removeItemAtPath:file error:NULL];
        [pins removeObjectAtIndex:i];
        savePins(pins);
        SGPlayFeedback(SGFeedbackToggle);
        SGLog(@"redesign home pins: unpinned %@", uri);
        return SGRHomePinUnpinned;
    }
    if (pins.count >= kMaxPins) {
        SGPlayFeedback(SGFeedbackEdge);
        return SGRHomePinFull;
    }
    NSMutableDictionary<NSString *, NSString *> *pin = [NSMutableDictionary dictionary];
    pin[@"uri"] = uri;
    pin[@"title"] = title.length ? title : @"Pinned";
    if (subtitle.length) pin[@"subtitle"] = subtitle;
    pin[@"type"] = type;
    if (artwork.length) pin[@"artwork"] = artwork;
    else if (cover) {
        NSData *jpeg = UIImageJPEGRepresentation(cover, 0.85);
        NSString *path = coverPath(uri);
        if (jpeg.length && [jpeg writeToFile:path atomically:YES]) pin[@"artworkFile"] = path;
    }
    [pins insertObject:[pin copy] atIndex:0];
    savePins(pins);
    SGPlayFeedback(SGFeedbackAdd);
    SGLog(@"redesign home pins: pinned %@ (%lu)", uri, (unsigned long)pins.count);
    return SGRHomePinPinned;
}

void SGRHomePinsClear(void) {
    for (NSDictionary<NSString *, NSString *> *pin in SGRHomePins()) {
        NSString *file = [pin[@"artworkFile"] isKindOfClass:NSString.class] ? pin[@"artworkFile"] : nil;
        if (file.length) [NSFileManager.defaultManager removeItemAtPath:file error:NULL];
    }
    savePins(@[]);
}

#pragma mark - reading the long-press sheet

static NSString *uriInValue(id value) {
    NSString *text = nil;
    if ([value isKindOfClass:NSString.class]) text = value;
    else if ([value isKindOfClass:NSURL.class]) text = ((NSURL *)value).absoluteString;
    if (!text.length) return nil;
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:
            @"spotify:(track|album|artist|playlist|episode|show):[0-9A-Za-z]{22}"
            options:0 error:NULL];
    });
    NSTextCheckingResult *match = [pattern firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    return match ? [text substringWithRange:match.range] : nil;
}

static NSString *artworkInValue(id value) {
    NSString *text = nil;
    if ([value isKindOfClass:NSString.class]) text = value;
    else if ([value isKindOfClass:NSURL.class]) text = ((NSURL *)value).absoluteString;
    if (!text.length) return nil;
    NSRange at = [text rangeOfString:@"i.scdn.co/image/"];
    if (at.location == NSNotFound) return nil;
    NSString *tail = [text substringFromIndex:at.location];
    NSCharacterSet *stop = [NSCharacterSet characterSetWithCharactersInString:@"\"' )"];
    NSRange end = [tail rangeOfCharacterFromSet:stop];
    if (end.location != NSNotFound) tail = [tail substringToIndex:end.location];
    return [@"https://" stringByAppendingString:tail];
}

// The objects a sheet's item may be named on: the sheet and its children, the table's
// delegate and data source, and the model objects their ivars hold, a few deep. Only ivars
// declared as a string or a URL are read as values; anything else is followed only when its
// class sounds like a menu or model, so Spotify's own machinery is left alone.
static void hunt(id object, int depth, NSMutableSet<NSValue *> *visited,
                 NSMutableArray<NSString *> *uris, NSMutableString *artwork) {
    if (!object || depth > 3) return;
    NSValue *key = [NSValue valueWithPointer:(__bridge const void *)object];
    if ([visited containsObject:key]) return;
    [visited addObject:key];

    for (NSString *name in @[@"uri", @"URI", @"spotifyURI", @"entityURI", @"itemURI",
                             @"trackURI", @"albumURI", @"artistURI", @"playlistURI"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(object_getClass(object), sel);
        if (!method) continue;
        const char *type = method_getTypeEncoding(method);
        if (!type || type[0] != '@' || method_getNumberOfArguments(method) != 2) continue;
        id value = nil;
        @try { value = ((id (*)(id, SEL))objc_msgSend)(object, sel); } @catch (NSException *e) { value = nil; }
        NSString *uri = uriInValue(value);
        if (uri && ![uris containsObject:uri]) [uris addObject:uri];
        if (!artwork.length) {
            NSString *found = artworkInValue(value);
            if (found) [artwork setString:found];
        }
    }

    for (Class cls = object_getClass(object); cls && cls != NSObject.class; cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (!type || type[0] != '@') continue;
            id value = nil;
            @try { value = object_getIvar(object, ivars[i]); } @catch (NSException *e) { value = nil; }
            if (!value) continue;
            if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSURL.class]) {
                NSString *uri = uriInValue(value);
                if (uri && ![uris containsObject:uri]) [uris addObject:uri];
                if (!artwork.length) {
                    NSString *found = artworkInValue(value);
                    if (found) [artwork setString:found];
                }
                continue;
            }
            if (depth == 3 || [value isKindOfClass:UIView.class] || [value isKindOfClass:UIViewController.class]
                || [value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]
                || [value isKindOfClass:NSArray.class] || [value isKindOfClass:NSDictionary.class]) continue;
            NSString *name = NSStringFromClass(object_getClass(value));
            for (NSString *word in @[@"ContextMenu", @"Menu", @"Model", @"Item", @"Entity", @"Track",
                                     @"Album", @"Artist", @"Playlist", @"Episode", @"Show", @"Header"]) {
                if ([name containsString:word]) { hunt(value, depth + 1, visited, uris, artwork); break; }
            }
        }
        free(ivars);
    }
}

NSDictionary *SGRHomePinItemInSheet(UIViewController *sheet) {
    UIView *view = sheet.viewIfLoaded;
    if (!view) return nil;

    // The header: labels and a square cover above the table, the context menu card's way.
    __block UITableView *table = nil;
    SGForEachView(view, ^(UIView *sub) {
        if (!table && [sub isKindOfClass:UITableView.class]) table = (UITableView *)sub;
    });
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    __block UIImageView *cover = nil;
    CGRect tableFrame = table ? [view convertRect:table.bounds fromView:table] : view.bounds;
    SGForEachView(view, ^(UIView *sub) {
        if (sub == view || sub.hidden || sub.alpha < 0.05) return;
        if (table && [sub isDescendantOfView:table]) return;
        CGRect frame = [view convertRect:sub.bounds fromView:sub];
        if (CGRectGetMaxY(frame) > CGRectGetMinY(tableFrame) + 4 || frame.size.height < 8) return;
        if ([sub isKindOfClass:UILabel.class] && ((UILabel *)sub).text.length) [labels addObject:(UILabel *)sub];
        CGSize size = sub.bounds.size;
        if (!cover && [sub isKindOfClass:UIImageView.class] && size.width >= 36 && size.width <= 96
            && fabs(size.width - size.height) <= 2) cover = (UIImageView *)sub;
    });
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGRect ra = [a convertRect:a.bounds toView:view], rb = [b convertRect:b.bounds toView:view];
        if (fabs(CGRectGetMinY(ra) - CGRectGetMinY(rb)) > 4)
            return CGRectGetMinY(ra) < CGRectGetMinY(rb) ? NSOrderedAscending : NSOrderedDescending;
        return CGRectGetMinX(ra) < CGRectGetMinX(rb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSString *title = labels.firstObject.text;
    NSString *subtitle = labels.count > 1 ? labels[1].text : nil;
    if (!title.length) return nil;

    NSMutableArray<NSString *> *uris = [NSMutableArray array];
    NSMutableString *artwork = [NSMutableString string];
    NSMutableSet<NSValue *> *visited = [NSMutableSet set];
    hunt(sheet, 0, visited, uris, artwork);
    for (UIViewController *child in sheet.childViewControllers) hunt(child, 0, visited, uris, artwork);
    if (table) {
        hunt(table.delegate, 0, visited, uris, artwork);
        hunt(table.dataSource, 0, visited, uris, artwork);
    }
    if (!uris.count) {
        // An entity page's own sheet: the page behind it names the item.
        for (UIViewController *page = sheet.presentingViewController; page; page = page.presentingViewController) {
            if (![page respondsToSelector:@selector(spt_pageURI)]) continue;
            id value = nil;
            @try { value = [(id)page performSelector:@selector(spt_pageURI)]; } @catch (NSException *e) { value = nil; }
            NSString *uri = uriInValue(value);
            if (uri) { [uris addObject:uri]; break; }
        }
    }
    if (!uris.count) {
        static NSString *logged;
        if (![logged isEqualToString:title]) {
            logged = [title copy];
            SGLog(@"redesign home pins: no URI named on the sheet for \"%@\"", title);
        }
        return nil;
    }

    // The line under the title says the kind ("Album - artist", "Playlist - owner"); a
    // song's says only the artist. The URI of that kind wins; else a lone candidate, else
    // the first track, so a playlist page's own URI never stands in for its song.
    NSString *kind = nil;
    NSString *line = subtitle.lowercaseString ?: @"";
    if ([line containsString:@"album"] || [line containsString:@"single"] || [line containsString:@" ep"]) kind = @"album";
    else if ([line containsString:@"playlist"]) kind = @"playlist";
    else if ([line isEqualToString:@"artist"]) kind = @"artist";
    else if ([line containsString:@"episode"]) kind = @"episode";
    else if ([line containsString:@"podcast"] || [line containsString:@"show"]) kind = @"show";
    NSString *uri = nil;
    for (NSString *candidate in uris) if (kind && [pinType(candidate) isEqualToString:kind]) { uri = candidate; break; }
    if (!uri && uris.count == 1) uri = uris.firstObject;
    if (!uri) for (NSString *candidate in uris) if ([pinType(candidate) isEqualToString:@"track"]) { uri = candidate; break; }
    if (!uri) uri = uris.firstObject;

    NSMutableDictionary *item = [NSMutableDictionary dictionary];
    item[@"uri"] = uri;
    item[@"title"] = title;
    if (subtitle.length) item[@"subtitle"] = subtitle;
    item[@"type"] = pinType(uri);
    if (artwork.length) item[@"artwork"] = [artwork copy];
    if (cover) item[@"coverView"] = cover;
    return item;
}

#pragma mark - the strip on Home

static char kStripKey, kBaseInsetKey, kCardPinKey, kLastInsetKey;
static __weak UIView *sg_page;
static __weak UIView *sg_header;
static __weak UIScrollView *sg_feed;
static BOOL sg_observing;

@interface SGRHomePinCard : UIControl
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *pin;
@property (nonatomic, strong) UIImageView *cover;
@property (nonatomic, strong) UIView *footer;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@end

@interface SGRHomePinCard (Actions)
- (void)pinCardTapped;
- (void)pinCardHeld:(UILongPressGestureRecognizer *)hold;
@end

@implementation SGRHomePinCard
@end

static NSCache<NSString *, UIImage *> *coverCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 24; });
    return cache;
}

static void loadCover(SGRHomePinCard *card) {
    NSDictionary<NSString *, NSString *> *pin = card.pin;
    NSString *uri = [pin[@"uri"] isKindOfClass:NSString.class] ? pin[@"uri"] : nil;
    if (!uri.length) return;
    UIImage *cached = [coverCache() objectForKey:uri];
    if (cached) { card.cover.image = cached; return; }
    NSString *file = [pin[@"artworkFile"] isKindOfClass:NSString.class] ? pin[@"artworkFile"] : nil;
    if (file.length) {
        UIImage *image = [UIImage imageWithContentsOfFile:file];
        if (image) { [coverCache() setObject:image forKey:uri]; card.cover.image = image; }
        return;
    }
    NSString *artwork = [pin[@"artwork"] isKindOfClass:NSString.class] ? pin[@"artwork"] : nil;
    NSURL *url = artwork.length ? [NSURL URLWithString:artwork] : nil;
    if (!url) return;
    __weak SGRHomePinCard *weakCard = card;
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = data.length ? [UIImage imageWithData:data] : nil;
        if (!image) return;
        [coverCache() setObject:image forKey:uri];
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRHomePinCard *current = weakCard;
            if (current && [current.pin[@"uri"] isEqualToString:uri]) {
                current.cover.image = image;
                SGRHomeTintForCover(image, ^(UIColor *color) {
                    if (color && [current.pin[@"uri"] isEqualToString:uri]) current.footer.backgroundColor = color;
                });
            }
        });
    }] resume];
}

static void openPin(NSDictionary<NSString *, NSString *> *pin) {
    NSURL *uri = [NSURL URLWithString:pin[@"uri"]];
    if (uri && SGOpenSpotifyURI(uri)) { SGPlayFeedback(SGFeedbackToggle); return; }
    SGLog(@"redesign home pins: could not open %@", pin[@"uri"]);
    SGPlayFeedback(SGFeedbackEdge);
}

static SGRHomePinCard *makeCard(NSDictionary<NSString *, NSString *> *pin, CGFloat width) {
    SGRHomePinCard *card = [SGRHomePinCard new];
    card.pin = pin;
    card.layer.cornerRadius = SGRRadiusCardValue();
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.masksToBounds = YES;
    card.backgroundColor = SGRNeutralField();
    card.accessibilityLabel = pin[@"title"];
    card.accessibilityHint = @"Opens it. Hold to unpin from Home.";

    UIImageView *cover = [UIImageView new];
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    cover.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    cover.frame = CGRectMake(0, 0, width, width);
    [card addSubview:cover];
    card.cover = cover;

    UIView *footer = [UIView new];
    footer.frame = CGRectMake(0, width, width, kFooter);
    footer.backgroundColor = SGRNeutralField();
    footer.userInteractionEnabled = NO;
    [card addSubview:footer];
    card.footer = footer;

    UILabel *title = [UILabel new];
    title.text = pin[@"title"];
    title.textColor = SGRPrimary();
    title.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightBold, UIContentSizeCategoryLarge);
    title.numberOfLines = 1;
    title.frame = CGRectMake(12, width + 10, width - 24, 22);
    title.userInteractionEnabled = NO;
    [card addSubview:title];
    card.titleLabel = title;

    UILabel *subtitle = [UILabel new];
    NSString *pinSubtitle = [pin[@"subtitle"] isKindOfClass:NSString.class] ? pin[@"subtitle"] : nil;
    subtitle.text = pinSubtitle.length ? pinSubtitle
        : [pin[@"type"] stringByReplacingCharactersInRange:NSMakeRange(0, 1)
             withString:[[pin[@"type"] substringToIndex:1] uppercaseString]];
    subtitle.textColor = SGRSecondary();
    subtitle.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryLarge);
    subtitle.numberOfLines = 1;
    subtitle.frame = CGRectMake(12, width + 34, width - 24, 20);
    subtitle.userInteractionEnabled = NO;
    [card addSubview:subtitle];
    card.subtitleLabel = subtitle;

    // The pin badge: this card is here because it was pinned, not because Spotify picked it.
    UIView *badge = [UIView new];
    badge.frame = CGRectMake(10, 10, 28, 28);
    badge.backgroundColor = SGRAccent();
    badge.layer.cornerRadius = 14;
    badge.userInteractionEnabled = NO;
    UIImageView *pinIcon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"pin.fill" withConfiguration:
            [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
    pinIcon.tintColor = UIColor.whiteColor;
    pinIcon.contentMode = UIViewContentModeCenter;
    pinIcon.frame = badge.bounds;
    [badge addSubview:pinIcon];
    [card addSubview:badge];

    [card addTarget:card action:@selector(pinCardTapped) forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc]
        initWithTarget:card action:@selector(pinCardHeld:)];
    hold.minimumPressDuration = 0.45;
    [card addGestureRecognizer:hold];
    loadCover(card);
    if (cover.image) {
        __weak SGRHomePinCard *weakCard = card;
        SGRHomeTintForCover(cover.image, ^(UIColor *color) {
            if (color) weakCard.footer.backgroundColor = color;
        });
    }
    return card;
}

@implementation SGRHomePinCard (Actions)
- (void)pinCardTapped { openPin(self.pin); }
- (void)pinCardHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    NSDictionary<NSString *, NSString *> *pin = self.pin;
    [UIView animateWithDuration:0.25 animations:^{
        self.alpha = 0;
        self.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL finished) {
        SGRHomePinToggle(pin[@"uri"], pin[@"title"], pin[@"subtitle"], pin[@"artwork"], nil);
    }];
}
@end

static UIScrollView *stripIn(UIView *page) {
    UIScrollView *strip = objc_getAssociatedObject(page, &kStripKey);
    if (!strip) {
        strip = [UIScrollView new];
        strip.showsHorizontalScrollIndicator = NO;
        strip.alwaysBounceHorizontal = YES;
        strip.backgroundColor = UIColor.clearColor;
        objc_setAssociatedObject(page, &kStripKey, strip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return strip;
}

static void rebuildStrip(UIScrollView *strip, CGFloat pageWidth) {
    NSArray<NSDictionary<NSString *, NSString *> *> *pins = SGRHomePins();
    CGFloat cardWidth = round(MIN(240, MAX(160, pageWidth * 0.52)));
    CGFloat cardHeight = cardWidth + kFooter;
    NSString *signature = [[pins valueForKey:@"uri"] componentsJoinedByString:@","];
    signature = [signature stringByAppendingFormat:@"|%.0f", cardWidth];
    if ([objc_getAssociatedObject(strip, &kCardPinKey) isEqualToString:signature]) return;
    objc_setAssociatedObject(strip, &kCardPinKey, signature, OBJC_ASSOCIATION_COPY_NONATOMIC);
    for (UIView *sub in [strip.subviews copy]) [sub removeFromSuperview];
    CGFloat x = SGRSideMargin;
    for (NSDictionary<NSString *, NSString *> *pin in pins) {
        SGRHomePinCard *card = makeCard(pin, cardWidth);
        card.frame = CGRectMake(x, 0, cardWidth, cardHeight);
        [strip addSubview:card];
        x += cardWidth + kStripGap;
    }
    strip.contentSize = CGSizeMake(MAX(pageWidth, x - kStripGap + SGRSideMargin), cardHeight);
}

void SGRHomePinsLayout(UIView *page, UIView *header, UIScrollView *feed) {
    if (!page) return;
    sg_page = page;
    sg_header = header;
    if (feed) sg_feed = feed;
    if (!sg_observing) {
        sg_observing = YES;
        [NSNotificationCenter.defaultCenter addObserverForName:SGRHomePinsChangedNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (sg_page) SGRHomePinsLayout(sg_page, sg_header, sg_feed);
        }];
    }
    UIScrollView *strip = stripIn(page);
    NSArray<NSDictionary<NSString *, NSString *> *> *pins = SGRHomePinsOn() ? SGRHomePins() : @[];
    CGFloat pageWidth = page.bounds.size.width;
    if (!pins.count || pageWidth < 100) {
        strip.hidden = YES;
        if (feed && objc_getAssociatedObject(feed, &kBaseInsetKey)) {
            // Give back only our extra, and only if the inset still stands where we
            // left it: Spotify may have moved it since (header, safe area), and
            // restoring the stale captured base would clobber that.
            UIEdgeInsets inset = feed.contentInset;
            CGFloat lastSet = [objc_getAssociatedObject(feed, &kLastInsetKey) doubleValue];
            CGFloat base = [objc_getAssociatedObject(feed, &kBaseInsetKey) doubleValue];
            if (fabs(inset.top - lastSet) <= 0.5) {
                inset.top = base;
                feed.contentInset = inset;
            }
            objc_setAssociatedObject(feed, &kBaseInsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(feed, &kLastInsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    rebuildStrip(strip, pageWidth);
    CGFloat cardWidth = round(MIN(240, MAX(160, pageWidth * 0.52)));
    CGFloat stripHeight = cardWidth + kFooter;
    CGFloat headerBottom = header ? CGRectGetMaxY([page convertRect:header.bounds fromView:header]) : 100;
    CGFloat offset = 0;
    if (feed) {
        if (!objc_getAssociatedObject(feed, &kBaseInsetKey))
            objc_setAssociatedObject(feed, &kBaseInsetKey, @(feed.contentInset.top), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat base = [objc_getAssociatedObject(feed, &kBaseInsetKey) doubleValue];
        UIEdgeInsets inset = feed.contentInset;
        // Spotify moving the inset under us (collapsing header, safe area) is a new
        // base, not a fight to win: fold its delta in instead of forcing the frozen
        // captured base back every layout pass, which oscillated contentOffset.
        NSNumber *lastSet = objc_getAssociatedObject(feed, &kLastInsetKey);
        if (lastSet && fabs(inset.top - lastSet.doubleValue) > 0.5) {
            base += inset.top - lastSet.doubleValue;
            objc_setAssociatedObject(feed, &kBaseInsetKey, @(base),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat wanted = base + stripHeight + kStripGap;
        if (fabs(inset.top - wanted) > 0.5) { inset.top = wanted; feed.contentInset = inset; }
        objc_setAssociatedObject(feed, &kLastInsetKey, @(wanted),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        offset = feed.contentOffset.y + feed.adjustedContentInset.top;
        if (!isfinite(offset)) offset = 0;
    }
    if (strip.superview != page) [page addSubview:strip];
    // Only reorder when it is not already under the header: insertSubview on an
    // existing subview removes and reinserts it, inside viewDidLayoutSubviews,
    // on every pass.
    if (header && strip.superview == page && header.superview == page
        && [page.subviews indexOfObject:strip] > [page.subviews indexOfObject:header])
        [page insertSubview:strip belowSubview:header];
    strip.hidden = NO;
    CGRect frame = CGRectMake(0, headerBottom + 4 - MAX(0, offset), pageWidth, stripHeight);
    if (!CGRectEqualToRect(strip.frame, frame)) strip.frame = frame;
    strip.alpha = offset > stripHeight ? 0 : 1;
}
