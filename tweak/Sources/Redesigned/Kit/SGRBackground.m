#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGLastTrack.h"
#import "SGRBackground.h"
#import "SGRAccent.h"
#import "SGRTokens.h"
#import <CoreImage/CoreImage.h>

NSNotificationName const SGRBackgroundDidChangeNotification = @"SGRBackgroundDidChange";

SGRBackgroundKind SGRBackgroundKindNow(void) {
    return (SGRBackgroundKind)MIN(4, MAX(0, SGInt(SGRKeyBackgroundKind, 0)));
}
BOOL SGRBackgroundOn(void) { return SGRBackgroundKindNow() != SGRBackgroundNone; }

BOOL SGRBackgroundAppliesTo(SGRBackgroundArea area) {
    if (!SGRBackgroundOn()) return NO;
    switch ((SGRBackgroundScope)MIN(3, MAX(0, SGInt(SGRKeyBackgroundScope, 0)))) {
        case SGRBackgroundEverywhere: return YES;
        case SGRBackgroundPlayerOnly: return area == SGRBackgroundAreaPlayer;
        case SGRBackgroundMenusOnly: return area == SGRBackgroundAreaMenus;
        case SGRBackgroundBrowseOnly: return area == SGRBackgroundAreaBrowse;
    }
    return NO;
}

void SGRBackgroundChanged(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGRBackgroundDidChangeNotification object:nil];
}

// Flat, tasteful two-stop packs, dark enough for white text at the top and the bottom.
static NSArray<NSArray<NSNumber *> *> *gradientPacks(void) {
    return @[
        @[@0x2A0E18, @0x000000],   // Pink / black
        @[@0x0B2536, @0x04101C],   // Ice
        @[@0x3A1608, @0x14060F],   // Sunset
        @[@0x1C1C1E, @0x000000],   // Mono
        @[@0x062A33, @0x02141C],   // Ocean
        @[@0x220B33, @0x0D0418],   // Grape
    ];
}
NSArray<NSString *> *SGRBackgroundGradientNames(void) {
    return @[@"Pink / black", @"Ice", @"Sunset", @"Mono", @"Ocean", @"Grape"];
}

NSURL *SGRBackgroundPhotoURL(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                          inDomains:NSUserDomainMask].firstObject;
    return [[[support URLByAppendingPathComponent:@"Vitrine" isDirectory:YES]
             URLByAppendingPathComponent:@"Background" isDirectory:YES]
            URLByAppendingPathComponent:@"photo.jpg"];
}
BOOL SGRBackgroundHasPhoto(void) {
    return [NSFileManager.defaultManager fileExistsAtPath:SGRBackgroundPhotoURL().path];
}

static UIImage *downscaled(UIImage *image, CGFloat longest) {
    CGFloat scale = MIN(1, longest / MAX(image.size.width, image.size.height));
    if (scale >= 1) return image;
    CGSize size = CGSizeMake(round(image.size.width * scale), round(image.size.height * scale));
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage *small = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return small;
}

void SGRBackgroundSavePhoto(UIImage *image) {
    if (!image) return;
    NSURL *url = SGRBackgroundPhotoURL();
    [NSFileManager.defaultManager createDirectoryAtURL:url.URLByDeletingLastPathComponent
                           withIntermediateDirectories:YES attributes:nil error:nil];
    // 1290 on the long side: full-screen on the phone, a fraction of a camera photo's weight.
    [UIImageJPEGRepresentation(downscaled(image, 1290), 0.85) writeToURL:url atomically:YES];
    SGRBackgroundChanged();
}
void SGRBackgroundRemovePhoto(void) {
    [NSFileManager.defaultManager removeItemAtURL:SGRBackgroundPhotoURL() error:nil];
    if (SGRBackgroundKindNow() == SGRBackgroundPhoto) SGSetInt(SGRKeyBackgroundKind, SGRBackgroundNone);
    SGRBackgroundChanged();
}

// The blur slider as a gaussian radius, rendered once per image and bucket off the main thread
// by the caller; a still photo never pays for a live blur while a page scrolls.
static UIImage *blurred(UIImage *image, CGFloat radius) {
    if (!image || radius < 1) return image;
    CIImage *input = [CIImage imageWithCGImage:image.CGImage];
    if (!input) return image;
    CIFilter *clamp = [CIFilter filterWithName:@"CIAffineClamp"];
    [clamp setValue:input forKey:kCIInputImageKey];
    CIFilter *blur = [CIFilter filterWithName:@"CIGaussianBlur"];
    [blur setValue:clamp.outputImage forKey:kCIInputImageKey];
    [blur setValue:@(radius) forKey:kCIInputRadiusKey];
    CIContext *context = [CIContext contextWithOptions:nil];
    CGImageRef out = [context createCGImage:blur.outputImage fromRect:input.extent];
    if (!out) return image;
    UIImage *result = [UIImage imageWithCGImage:out scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(out);
    return result;
}

@interface SGRBackgroundView () <SGPlayerStateObserver>
@end

@implementation SGRBackgroundView {
    UIImageView *_image;
    CAGradientLayer *_gradient;
    UIView *_dim;
    NSString *_shownKey;    // what the image view holds, so a refresh of the same thing is a no-op
    NSString *_coverURI;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.backgroundColor = UIColor.blackColor;
    _image = [UIImageView new];
    _image.contentMode = UIViewContentModeScaleAspectFill;
    _image.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_image];
    _gradient = [CAGradientLayer layer];
    _gradient.startPoint = CGPointMake(0.5, 0);
    _gradient.endPoint = CGPointMake(0.5, 1);
    [self.layer addSublayer:_gradient];
    _dim = [UIView new];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_dim];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh)
                                               name:SGRBackgroundDidChangeNotification object:nil];
    SGAddPlayerStateObserver(self);
    [self refresh];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _image.frame = self.bounds;
    _gradient.frame = self.bounds;
    _dim.frame = self.bounds;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (SGRBackgroundKindNow() == SGRBackgroundCover) [self refresh];
}
- (void)playerStateDidReport:(SPTPlayerState *)state {}

- (void)showImage:(UIImage *)image key:(NSString *)key {
    if ([_shownKey isEqualToString:key]) return;
    _shownKey = key;
    CGFloat radius = SGInt(SGRKeyBackgroundBlur, 35) / 100.0 * 40;
    if (!image || radius < 1) {
        _image.image = image;
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *soft = blurred(image, radius);
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([self->_shownKey isEqualToString:key]) self->_image.image = soft;
        });
    });
}

- (void)refresh {
    SGRBackgroundKind kind = SGRBackgroundKindNow();
    CGFloat dim = MIN(80, MAX(0, SGInt(SGRKeyBackgroundDim, 45))) / 100.0;
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:kind == SGRBackgroundColor
                                                        || kind == SGRBackgroundGradient ? dim * 0.4 : dim];
    _gradient.hidden = kind != SGRBackgroundGradient;
    _image.hidden = kind == SGRBackgroundColor || kind == SGRBackgroundGradient || kind == SGRBackgroundNone;
    self.backgroundColor = UIColor.blackColor;
    switch (kind) {
        case SGRBackgroundNone:
            [self showImage:nil key:@"none"];
            break;
        case SGRBackgroundPhoto: {
            NSString *key = [NSString stringWithFormat:@"photo-%ld-%ld",
                             (long)SGInt(SGRKeyBackgroundBlur, 35),
                             (long)[NSFileManager.defaultManager attributesOfItemAtPath:SGRBackgroundPhotoURL().path
                                                                                   error:nil].fileModificationDate.timeIntervalSince1970];
            if (![_shownKey isEqualToString:key])
                [self showImage:[UIImage imageWithContentsOfFile:SGRBackgroundPhotoURL().path] key:key];
            break;
        }
        case SGRBackgroundCover: {
            SGShownTrack *shown = SGShownTrackNow();
            NSString *uri = shown.current ? shown.uri : nil;
            if (!uri) {
                _coverURI = nil;
                [self showImage:nil key:@"cover-none"];
                break;
            }
            NSString *key = [NSString stringWithFormat:@"cover-%@-%ld", uri,
                             (long)SGInt(SGRKeyBackgroundBlur, 35)];
            if ([_shownKey isEqualToString:key]) break;
            _coverURI = uri;
            __weak SGRBackgroundView *weakSelf = self;
            SGShownTrackArtwork(shown, ^(UIImage *image) {
                SGRBackgroundView *view = weakSelf;
                if (view && [view->_coverURI isEqualToString:uri]) [view showImage:image key:key];
            });
            break;
        }
        case SGRBackgroundColor:
            self.backgroundColor = SGColorRGB(SGInt(SGRKeyBackgroundColor, 0x141018));
            [self showImage:nil key:@"color"];
            break;
        case SGRBackgroundGradient: {
            NSInteger index = MIN((NSInteger)gradientPacks().count - 1,
                                  MAX(0, SGInt(SGRKeyBackgroundGradient, 0)));
            NSArray<NSNumber *> *pack = gradientPacks()[(NSUInteger)index];
            _gradient.colors = @[(id)SGColorRGB(pack[0].integerValue).CGColor,
                                 (id)SGColorRGB(pack[1].integerValue).CGColor];
            [self showImage:nil key:@"gradient"];
            break;
        }
    }
}

@end

static char kBackgroundViewKey, kClearedColorKey, kClearedFlagKey;

// The dark backdrop Dieu pointed at on Home is not the scroll view: it is the full-page
// container views Spotify stacks over the page (HomePageView, YourLibraryContentView, the
// Browse list's parents, child controllers' views), each opaque #121212 turned black by
// SGRAmoled.x. Clearing only scroll views left those covering the background view whole.
// So: clear every full-page container and scroll view down the hierarchy, and each cell's
// own paint (the card inside a cell keeps its surface), saving what each view had so None
// and a scope change put the shipped look back exactly. Cards, covers, labels, controls
// and glass are never touched: they are not full-page, or are pruned below.
static void clearOne(UIView *view) {
    UIColor *color = view.backgroundColor;
    if (!color || [color isEqual:UIColor.clearColor]) return;
    CGFloat alpha = 1;
    [color getRed:nil green:nil blue:nil alpha:&alpha];
    if (alpha < 0.05) return;
    // First clear saves the shipped color; a repaint by Spotify while cleared becomes
    // the color to restore, so None never resurrects a stale one.
    objc_setAssociatedObject(view, &kClearedColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.backgroundColor = UIColor.clearColor;
}

static void clearPageBackgrounds(UIView *view, UIView *root, SGRBackgroundView *background,
                                 NSInteger depth) {
    if (depth > 10 || view == background) return;
    if ([view isKindOfClass:UICollectionViewCell.class]
        || [view isKindOfClass:UITableViewCell.class]) {
        clearOne(view);
        UIView *content = [view isKindOfClass:UICollectionViewCell.class]
            ? ((UICollectionViewCell *)view).contentView : ((UITableViewCell *)view).contentView;
        if (content) clearOne(content);
        return;   // the card inside keeps its surface
    }
    if ([view isKindOfClass:UILabel.class] || [view isKindOfClass:UIImageView.class]
        || [view isKindOfClass:UIControl.class] || [view isKindOfClass:UIVisualEffectView.class]
        || [view isKindOfClass:UITextView.class])
        return;
    BOOL fullPage = view.bounds.size.width >= root.bounds.size.width * 0.85
        && view.bounds.size.height >= root.bounds.size.height * 0.45;
    if (fullPage || [view isKindOfClass:UIScrollView.class]) clearOne(view);
    if ([view isKindOfClass:UIScrollView.class]) {
        UIView *behind = ((UIScrollView *)view).backgroundView;
        if (behind && behind != background
            && behind.bounds.size.height >= root.bounds.size.height * 0.45)
            clearOne(behind);
    }
    for (UIView *child in view.subviews) clearPageBackgrounds(child, root, background, depth + 1);
}

static void restorePageBackgrounds(UIView *view, NSInteger depth) {
    if (depth > 10) return;
    UIColor *saved = objc_getAssociatedObject(view, &kClearedColorKey);
    if (saved) {
        view.backgroundColor = saved;
        objc_setAssociatedObject(view, &kClearedColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([view isKindOfClass:UIScrollView.class]) {
        UIView *behind = ((UIScrollView *)view).backgroundView;
        UIColor *behindSaved = behind ? objc_getAssociatedObject(behind, &kClearedColorKey) : nil;
        if (behindSaved) {
            behind.backgroundColor = behindSaved;
            objc_setAssociatedObject(behind, &kClearedColorKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    if ([view isKindOfClass:UICollectionViewCell.class]
        || [view isKindOfClass:UITableViewCell.class]) {
        UIView *content = [view isKindOfClass:UICollectionViewCell.class]
            ? ((UICollectionViewCell *)view).contentView : ((UITableViewCell *)view).contentView;
        if (content) restorePageBackgrounds(content, depth + 1);
        return;
    }
    for (UIView *child in view.subviews) restorePageBackgrounds(child, depth + 1);
}

void SGRApplyBackground(UIViewController *controller, SGRBackgroundArea area) {
    if (!controller.isViewLoaded) return;
    SGRBackgroundView *background = objc_getAssociatedObject(controller, &kBackgroundViewKey);
    if (!SGRBackgroundAppliesTo(area)) {
        if (!background && !objc_getAssociatedObject(controller, &kClearedFlagKey)) return;
        [background removeFromSuperview];
        if ([controller.view isKindOfClass:UITableView.class]
            && ((UITableView *)controller.view).backgroundView == background)
            ((UITableView *)controller.view).backgroundView = nil;
        restorePageBackgrounds(controller.view, 0);
        objc_setAssociatedObject(controller, &kClearedFlagKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    // A child controller inside a page that already carries the background (Home's feed
    // controller inside Funkis, Library/Search children) only needs its containers
    // cleared; a second background view of its own would just cover the first.
    for (UIViewController *parent = controller.parentViewController; parent;
         parent = parent.parentViewController) {
        SGRBackgroundView *above = objc_getAssociatedObject(parent, &kBackgroundViewKey);
        if (above && above.superview) {
            clearPageBackgrounds(controller.view, controller.view, above, 0);
            objc_setAssociatedObject(controller, &kClearedFlagKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
    }
    if (!background) {
        background = [SGRBackgroundView new];
        objc_setAssociatedObject(controller, &kBackgroundViewKey, background,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    background.frame = controller.view.bounds;
    background.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if ([controller.view isKindOfClass:UITableView.class]) {
        // A table's subviews scroll with its rows; its backgroundView stays put behind them.
        UITableView *table = (UITableView *)controller.view;
        if (table.backgroundView != background) table.backgroundView = background;
    } else if (background.superview != controller.view) {
        [controller.view insertSubview:background atIndex:0];
    } else if (controller.view.subviews.firstObject != background) {
        [controller.view sendSubviewToBack:background];
    }
    // Opaque black under the background view, so transitions never ghost the page beneath;
    // the background view itself is opaque and covers it where a background applies.
    controller.view.backgroundColor = UIColor.blackColor;
    clearPageBackgrounds(controller.view, controller.view, background, 0);
    objc_setAssociatedObject(controller, &kClearedFlagKey, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - the page

@interface SGRBackgroundPageView : UIView <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation SGRBackgroundPageView {
    SGRBackgroundView *_preview;
    UILabel *_previewTitle;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _preview = [SGRBackgroundView new];
    _preview.layer.cornerRadius = 18;
    _preview.clipsToBounds = YES;
    _preview.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_preview];
    _previewTitle = [UILabel new];
    _previewTitle.textColor = UIColor.whiteColor;
    _previewTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    _previewTitle.translatesAutoresizingMaskIntoConstraints = NO;
    [_preview addSubview:_previewTitle];
    // A Home in miniature over the background -- filter chips and shortcut cards on the
    // dark backdrop the background replaces -- so the preview shows the page Dieu means,
    // not only a song title. Cards are translucent the way the real ones go.
    UIStackView *chips = [UIStackView new];
    chips.axis = UILayoutConstraintAxisHorizontal;
    chips.spacing = 8;
    chips.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSString *name in @[@"All", @"Music", @"Podcasts"]) {
        UILabel *chip = [UILabel new];
        chip.text = [NSString stringWithFormat:@"  %@  ", name];
        chip.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        chip.textColor = UIColor.whiteColor;
        chip.backgroundColor = [name isEqualToString:@"All"]
            ? [UIColor colorWithRed:0x1D / 255.0 green:0xB9 / 255.0 blue:0x54 / 255.0 alpha:0.9]
            : [UIColor colorWithWhite:1 alpha:0.14];
        chip.layer.cornerRadius = 15;
        chip.clipsToBounds = YES;
        [chip.heightAnchor constraintEqualToConstant:30].active = YES;
        [chips addArrangedSubview:chip];
    }
    [_preview addSubview:chips];
    UIStackView *cards = [UIStackView new];
    cards.axis = UILayoutConstraintAxisVertical;
    cards.spacing = 8;
    cards.distribution = UIStackViewDistributionFillEqually;
    cards.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSArray<NSString *> *pair in @[@[@"Liked Songs", @"Your playlists"],
                                        @[@"Made for you", @"Recently played"]]) {
        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 8;
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSString *name in pair) {
            UILabel *card = [UILabel new];
            card.text = [NSString stringWithFormat:@"  %@", name];
            card.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
            card.textColor = UIColor.whiteColor;
            card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
            card.layer.cornerRadius = 8;
            card.clipsToBounds = YES;
            [row addArrangedSubview:card];
        }
        [cards addArrangedSubview:row];
    }
    [_preview addSubview:cards];
    [NSLayoutConstraint activateConstraints:@[
        [chips.topAnchor constraintEqualToAnchor:_preview.topAnchor constant:14],
        [chips.leadingAnchor constraintEqualToAnchor:_preview.leadingAnchor constant:16],
        [cards.topAnchor constraintEqualToAnchor:chips.bottomAnchor constant:12],
        [cards.leadingAnchor constraintEqualToAnchor:_preview.leadingAnchor constant:16],
        [cards.trailingAnchor constraintEqualToAnchor:_preview.trailingAnchor constant:-16],
        [cards.heightAnchor constraintEqualToConstant:76],
    ]];
    UILabel *note = [UILabel new];
    note.text = @"Home, with the song playing now. Updates live.";
    note.font = [UIFont systemFontOfSize:12];
    note.textColor = [UIColor colorWithWhite:1 alpha:0.4];
    note.textAlignment = NSTextAlignmentCenter;
    note.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:note];
    [NSLayoutConstraint activateConstraints:@[
        [_preview.topAnchor constraintEqualToAnchor:self.topAnchor constant:6],
        [_preview.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [_preview.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [_preview.heightAnchor constraintEqualToConstant:196],
        [_previewTitle.leadingAnchor constraintEqualToAnchor:_preview.leadingAnchor constant:16],
        [_previewTitle.bottomAnchor constraintEqualToAnchor:_preview.bottomAnchor constant:-16],
        [note.topAnchor constraintEqualToAnchor:_preview.bottomAnchor constant:8],
        [note.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [note.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [note.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
    ]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshTitle)
                                               name:SGRBackgroundDidChangeNotification object:nil];
    [self refreshTitle];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)refreshTitle {
    SGShownTrack *shown = SGShownTrackNow();
    _previewTitle.text = shown.current ? (shown.title ?: @"Now playing") : @"Nothing playing";
    [_preview refresh];
}

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(size.width, 242);
}

- (void)pickPhoto {
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
        didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!image) return;
    SGRBackgroundSavePhoto(image);
    SGSetInt(SGRKeyBackgroundKind, SGRBackgroundPhoto);
    SGRBackgroundChanged();
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

@end

static SGRBackgroundPageView *sg_backgroundHeader;

UIViewController *SGRBackgroundPage(void) {
    sg_backgroundHeader = [SGRBackgroundPageView new];
    SGModRow *kind = SGChoiceRow(@"Background", @"Behind the app, per the scope below",
                                 SGRKeyBackgroundKind,
                                 @[@"None", @"Your photo", @"Cover art", @"Color", @"Gradient"], 0);
    kind.choiceNotes = @[@"The shipped look", @"A photo from your library",
                         @"The playing song's cover, blurred, changing every song",
                         @"One flat color", @"A preset pack"];
    kind.appliesAtOnce = YES;
    kind.isNew = YES;
    kind.chosen = ^(NSInteger index) {
        if (index == SGRBackgroundPhoto && !SGRBackgroundHasPhoto()) [sg_backgroundHeader pickPhoto];
        SGRBackgroundChanged();
    };
    SGModRow *photo = SGStatActionRow(@"Your photo", @"Pick the picture the photo background shows",
                                      ^NSString *{ return SGRBackgroundHasPhoto() ? @"Picked" : @"None"; },
                                      ^{ [sg_backgroundHeader pickPhoto]; });
    photo.appliesAtOnce = YES;
    photo.isNew = YES;
    SGModRow *remove = SGStatActionRow(@"Remove photo", nil, nil, ^{
        SGRBackgroundRemovePhoto();
    });
    remove.appliesAtOnce = YES;
    remove.visible = ^BOOL { return SGRBackgroundHasPhoto(); };
    SGModRow *color = SGStatActionRow(@"Color", @"The flat color background", ^NSString *{
        return [NSString stringWithFormat:@"#%06lX", (long)SGInt(SGRKeyBackgroundColor, 0x141018)];
    }, ^{
        SGPickColor(@"Background color", SGInt(SGRKeyBackgroundColor, 0x141018), ^(NSInteger rgb) {
            SGSetInt(SGRKeyBackgroundColor, rgb);
            SGSetInt(SGRKeyBackgroundKind, SGRBackgroundColor);
            SGRBackgroundChanged();
        });
    });
    color.swatch = ^UIColor *{ return SGColorRGB(SGInt(SGRKeyBackgroundColor, 0x141018)); };
    color.appliesAtOnce = YES;
    color.isNew = YES;
    SGModRow *gradient = SGChoiceRow(@"Gradient", nil, SGRKeyBackgroundGradient,
                                     SGRBackgroundGradientNames(), 0);
    gradient.appliesAtOnce = YES;
    gradient.isNew = YES;
    gradient.chosen = ^(NSInteger index) {
        SGSetInt(SGRKeyBackgroundKind, SGRBackgroundGradient);
        SGRBackgroundChanged();
    };
    SGModRow *scope = SGChoiceRow(@"Shows on", nil, SGRKeyBackgroundScope,
                                  @[@"Everywhere", @"Player only", @"Menus only",
                                    @"Home, Library, Search"], 0);
    scope.appliesAtOnce = YES;
    scope.isNew = YES;
    scope.chosen = ^(NSInteger index) { SGRBackgroundChanged(); };
    SGModRow *blur = SGSliderRow(@"Blur", @"How soft a photo or cover sits behind the text",
                                 0, 100, 5,
                                 ^double { return SGInt(SGRKeyBackgroundBlur, 35); },
                                 ^(double value) {
                                     SGSetInt(SGRKeyBackgroundBlur, (NSInteger)value);
                                     SGRBackgroundChanged();
                                 },
                                 ^NSString *(double value) {
                                     return [NSString stringWithFormat:@"%.0f%%", value];
                                 });
    blur.appliesAtOnce = YES;
    blur.isNew = YES;
    SGModRow *dim = SGSliderRow(@"Dim", @"Darkening over the background, for readability",
                                0, 80, 5,
                                ^double { return SGInt(SGRKeyBackgroundDim, 45); },
                                ^(double value) {
                                    SGSetInt(SGRKeyBackgroundDim, (NSInteger)value);
                                    SGRBackgroundChanged();
                                },
                                ^NSString *(double value) {
                                    return [NSString stringWithFormat:@"%.0f%%", value];
                                });
    dim.appliesAtOnce = YES;
    dim.isNew = YES;
    // One-tap presets, swatched: the shipped black and the dark gray of the screenshot
    // included, so the backdrop can be matched without opening the color picker.
    NSMutableArray<SGModRow *> *presets = [NSMutableArray array];
    NSArray<NSArray *> *presetSpecs = @[
        @[@"Black", @(SGRBackgroundColor), @0x000000],
        @[@"Dark gray", @(SGRBackgroundColor), @0x121212],
        @[@"Charcoal", @(SGRBackgroundColor), @0x1C1C1E],
        @[@"Deep pink", @(SGRBackgroundColor), @0x2A0E18],
        @[@"Pink / black", @(SGRBackgroundGradient), @0],
        @[@"Ice", @(SGRBackgroundGradient), @1],
        @[@"Sunset", @(SGRBackgroundGradient), @2],
        @[@"Mono", @(SGRBackgroundGradient), @3],
    ];
    for (NSArray *spec in presetSpecs) {
        NSString *name = spec[0];
        SGRBackgroundKind presetKind = (SGRBackgroundKind)[spec[1] integerValue];
        NSInteger value = [spec[2] integerValue];
        SGModRow *preset = SGStatActionRow(name, nil, ^NSString *{
            BOOL chosen = SGRBackgroundKindNow() == presetKind
                && SGInt(presetKind == SGRBackgroundColor ? SGRKeyBackgroundColor
                                                          : SGRKeyBackgroundGradient,
                         presetKind == SGRBackgroundColor ? 0x141018 : 0) == value;
            return chosen ? @"On" : nil;
        }, ^{
            if (presetKind == SGRBackgroundColor) SGSetInt(SGRKeyBackgroundColor, value);
            else SGSetInt(SGRKeyBackgroundGradient, value);
            SGSetInt(SGRKeyBackgroundKind, presetKind);
            SGRBackgroundChanged();
        });
        preset.swatch = ^UIColor *{
            return presetKind == SGRBackgroundColor
                ? SGColorRGB(value)
                : SGColorRGB([gradientPacks()[(NSUInteger)value][0] integerValue]);
        };
        preset.appliesAtOnce = YES;
        preset.isNew = YES;
        [presets addObject:SGWithTile(preset, @"circle.lefthalf.filled", UIColor.systemPinkColor)];
    }
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Background"
                                                 intro:@"Applies at once. Cards go slightly "
                                                       @"translucent so it shows through."
                                              sections:@[
        SGSection(nil, @[SGWithTile(kind, @"photo.on.rectangle.angled", UIColor.systemPinkColor),
                         SGWithTile(photo, @"photo", UIColor.systemPinkColor),
                         SGWithTile(remove, @"trash", UIColor.systemPinkColor)]),
        SGSection(@"Presets", presets),
        SGSection(@"Color and gradient",
                  @[SGWithTile(color, @"paintpalette.fill", UIColor.systemPinkColor),
                    SGWithTile(gradient, @"rectangle.bottomhalf.filled", UIColor.systemPinkColor)]),
        SGSection(@"Where and how strong",
                  @[SGWithTile(scope, @"rectangle.3.group", UIColor.systemPinkColor),
                    SGWithTile(blur, @"drop.fill", UIColor.systemPinkColor),
                    SGWithTile(dim, @"moon.fill", UIColor.systemPinkColor)]),
    ] footer:nil];
    page.homeHeader = sg_backgroundHeader;
    return page;
}

SGModRow *SGRBackgroundRow(void) {
    SGModRow *row = SGPageRow(@"Background", ^UIViewController *{ return SGRBackgroundPage(); });
    row.subtitle = @"Your photo, the cover, a color or a gradient";
    row.isNew = YES;
    row.appliesAtOnce = YES;
    return SGWithTile(row, @"photo.on.rectangle.angled", UIColor.systemPinkColor);
}
