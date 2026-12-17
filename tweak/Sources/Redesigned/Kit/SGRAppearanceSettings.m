#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Fonts/Fonts.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGLastTrack.h"
#import "SGRAccent.h"
#import "SGRTokens.h"
#import "SGRHaptics.h"
#import "SGRBackground.h"
#import "SGRSkeleton.h"
#import "SGRAnimatedCover.h"
#import "SGRArtwork.h"

// The Appearance page: a live preview, one-tap themes, a make-your-own builder (name, accent,
// background, font, saved together and shareable as a code) and the app icons, over the rows below
// (accent color, plain checkmark, font). A preset applies at once; the builder previews until Save.
// Either way the full look lands after a restart, which the preview says.
static NSArray<NSDictionary *> *themes(void) {
    return @[
        @{@"name": @"Pink / black", @"accent": @0xFF5C8A, @"background": @0, @"font": @(SGAppFontMinecraft)},
        @{@"name": @"Spotify", @"accent": @-1, @"background": @0, @"font": @(SGAppFontSpotify)},
        @{@"name": @"Apple Music", @"accent": @(SGAppleMusicRed), @"background": @0, @"font": @(SGAppFontSystem)},
        @{@"name": @"Mono", @"accent": @0xFFFFFF, @"background": @0, @"font": @(SGAppFontMono)},
        @{@"name": @"Ice", @"accent": @0x64D2FF, @"background": @1, @"font": @(SGAppFontRounded)},
    ];
}

NSArray<NSString *> *SGRThemePresetNames(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSDictionary *theme in themes()) [names addObject:theme[@"name"]];
    return names;
}

NSInteger SGRThemePresetAccent(NSUInteger index) {
    return index < themes().count ? [themes()[index][@"accent"] integerValue] : SGRDefaultAccent;
}

void SGRSetAccentRGB(NSInteger rgb) {
    SGSetInt(SGRKeyAccent, rgb);
    if (rgb >= 0) SGSetInt(SGRKeyAccentCustom, rgb);
}

// The same writes themeTapped: makes, without its restart offer: the setup flow ends in its own.
void SGRApplyThemePreset(NSUInteger index) {
    if (index >= themes().count) return;
    NSDictionary *theme = themes()[index];
    SGRSetAccentRGB([theme[@"accent"] integerValue]);
    SGSetInt(SGRKeyThemeBackground, [theme[@"background"] integerValue]);
    SGSetInt(SGKeyAppFont, [theme[@"font"] integerValue]);
    [NSUserDefaults.standardUserDefaults setObject:theme[@"name"] forKey:SGRKeyThemeName];
}

static UIColor *darkened(NSInteger rgb, CGFloat share) {
    UIColor *color = SGColorRGB(rgb < 0 ? SGSpotifyGreen : rgb);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return [UIColor colorWithRed:r * share green:g * share blue:b * share alpha:1];
}

static NSURL *customIconURL(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                          inDomains:NSUserDomainMask].firstObject;
    return [[[support URLByAppendingPathComponent:@"Vitrine" isDirectory:YES]
             URLByAppendingPathComponent:@"Icon" isDirectory:YES]
            URLByAppendingPathComponent:@"Custom.png"];
}

@interface SGRAppearanceHeaderView : UIView <UIImagePickerControllerDelegate, UINavigationControllerDelegate, SGPlayerStateObserver>
@end

@implementation SGRAppearanceHeaderView {
    NSInteger _accent;      // 0xRRGGBB, or -1 for Spotify's green
    NSInteger _background;  // 0 black, 1 tinted, 2 cover color
    NSInteger _font;        // SGAppFont
    BOOL _building;
    BOOL _restartPrompted;  // fallback once-per-visit flag when no SGModPage is above the header
    UIView *_preview;
    SGRBackgroundView *_previewBackground;
    UIView *_cover;
    UIImageView *_coverImage;
    UIImageView *_coverPlaceholder;
    UIView *_play;
    UIImageView *_playGlyph;
    UIView *_progress;
    NSLayoutConstraint *_progressWidth;
    UILabel *_previewTitle;
    UILabel *_previewArtist;
    UILabel *_previewTaken;
    UILabel *_previewLeft;
    NSString *_previewTrackURI;
    UIStackView *_themeGrid;
    UIView *_builder;
    UITextField *_nameField;
    UIStackView *_swatches;
    UIStackView *_backgroundChips;
    UIStackView *_fontChips;
    UIStackView *_iconRow;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _accent = SGInt(SGRKeyAccent, SGRDefaultAccent);
    _background = SGInt(SGRKeyThemeBackground, 0);
    _font = SGAppFontChosen();

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:6],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
    ]];

    [stack addArrangedSubview:[self previewCard]];
    [stack addArrangedSubview:[self note:@"Preview updates live. The full look applies after restarting Spotify."]];
    [stack addArrangedSubview:[self heading:@"THEME"]];
    _themeGrid = [self grid];
    [stack addArrangedSubview:_themeGrid];
    _builder = [self builderCard];
    _builder.hidden = YES;
    [stack addArrangedSubview:_builder];
    [stack addArrangedSubview:[self heading:@"APP ICON"]];
    _iconRow = [UIStackView new];
    _iconRow.axis = UILayoutConstraintAxisHorizontal;
    _iconRow.spacing = 12;
    _iconRow.alignment = UIStackViewAlignmentTop;
    [stack addArrangedSubview:_iconRow];

    [self rebuildThemes];
    [self rebuildBuilder];
    [self rebuildIcons];
    [self refreshPreview];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshPreview)
                                               name:SGRBackgroundDidChangeNotification object:nil];
    SGAddPlayerStateObserver(self);
    [self reloadPreviewTrack];
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width > 0 ? size.width : self.bounds.size.width;
    return [self systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                 withHorizontalFittingPriority:UILayoutPriorityRequired
                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
}

// The header sits in the table's header view, whose height the page reads from sizeThatFits on
// layout; a builder opening or an icon arriving asks for that layout again.
- (void)relayout {
    for (UIView *view = self.superview; view; view = view.superview) {
        if ([view isKindOfClass:UITableView.class]) {
            UITableView *table = (UITableView *)view;
            CGFloat width = table.bounds.size.width;
            self.frame = CGRectMake(0, 0, width, [self sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
            table.tableHeaderView = self;
            return;
        }
    }
    [self setNeedsLayout];
}

#pragma mark - pieces

- (UILabel *)heading:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    label.textColor = SGGrey();
    return label;
}

- (UILabel *)note:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:12];
    label.textColor = [UIColor colorWithWhite:1 alpha:0.4];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    return label;
}

- (UIView *)previewCard {
    _preview = [UIView new];
    _preview.layer.cornerRadius = 18;
    _preview.backgroundColor = SGCardBackground();
    _preview.layer.borderWidth = 1;
    _preview.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.04].CGColor;
    _preview.clipsToBounds = YES;
    _previewBackground = [[SGRBackgroundView alloc] initWithFrame:CGRectMake(0, 0, 400, 200)];
    _previewBackground.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_preview addSubview:_previewBackground];
    _cover = [UIView new];
    _cover.layer.cornerRadius = 12;
    _cover.clipsToBounds = YES;
    _coverImage = [UIImageView new];
    _coverImage.contentMode = UIViewContentModeScaleAspectFill;
    _coverImage.translatesAutoresizingMaskIntoConstraints = NO;
    [_cover addSubview:_coverImage];
    _coverPlaceholder = SGSymbolView(@"music.note", 20, UIImageSymbolWeightSemibold, 56);
    _coverPlaceholder.tintColor = [UIColor colorWithWhite:1 alpha:0.75];
    _coverPlaceholder.translatesAutoresizingMaskIntoConstraints = NO;
    [_cover addSubview:_coverPlaceholder];
    [NSLayoutConstraint activateConstraints:@[
        [_coverImage.topAnchor constraintEqualToAnchor:_cover.topAnchor],
        [_coverImage.leadingAnchor constraintEqualToAnchor:_cover.leadingAnchor],
        [_coverImage.trailingAnchor constraintEqualToAnchor:_cover.trailingAnchor],
        [_coverImage.bottomAnchor constraintEqualToAnchor:_cover.bottomAnchor],
        [_coverPlaceholder.centerXAnchor constraintEqualToAnchor:_cover.centerXAnchor],
        [_coverPlaceholder.centerYAnchor constraintEqualToAnchor:_cover.centerYAnchor],
        [_coverPlaceholder.widthAnchor constraintEqualToConstant:56],
        [_coverPlaceholder.heightAnchor constraintEqualToConstant:56],
    ]];
    _previewTitle = [UILabel new];
    _previewTitle.text = @"Nothing playing";
    _previewTitle.textColor = UIColor.whiteColor;
    _previewArtist = [UILabel new];
    _previewArtist.text = @"Play a song and it shows here";
    _previewArtist.font = [UIFont systemFontOfSize:13];
    _previewArtist.textColor = SGGrey();
    _play = [UIView new];
    _play.layer.cornerRadius = 17;
    // A real SF Symbol, never a text glyph: a glyph triangle renders as an emoji on iOS.
    _playGlyph = SGSymbolView(@"play.fill", 13, UIImageSymbolWeightBold, 34);
    _playGlyph.tintColor = UIColor.whiteColor;
    _playGlyph.frame = CGRectMake(1, 0, 34, 34);   // a point right, where a play triangle sits optically
    [_play addSubview:_playGlyph];

    UIView *bar = [UIView new];
    bar.layer.cornerRadius = 2;
    bar.backgroundColor = [UIColor colorWithRed:0x39/255.0 green:0x39/255.0 blue:0x3D/255.0 alpha:1];
    _progress = [UIView new];
    _progress.layer.cornerRadius = 2;
    [bar addSubview:_progress];
    UILabel *taken = [UILabel new];
    _previewTaken = taken;
    taken.text = @"0:00";
    UILabel *left = [UILabel new];
    _previewLeft = left;
    left.text = @"-0:00";
    for (UILabel *time in @[taken, left]) {
        time.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
        time.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    }

    for (UIView *view in @[_cover, _previewTitle, _previewArtist, _play, bar, taken, left]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [_preview addSubview:view];
    }
    _progress.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_cover.topAnchor constraintEqualToAnchor:_preview.topAnchor constant:14],
        [_cover.leadingAnchor constraintEqualToAnchor:_preview.leadingAnchor constant:14],
        [_cover.widthAnchor constraintEqualToConstant:56],
        [_cover.heightAnchor constraintEqualToConstant:56],
        [_previewTitle.topAnchor constraintEqualToAnchor:_cover.topAnchor constant:6],
        [_previewTitle.leadingAnchor constraintEqualToAnchor:_cover.trailingAnchor constant:12],
        [_previewTitle.trailingAnchor constraintLessThanOrEqualToAnchor:_play.leadingAnchor constant:-10],
        [_previewArtist.topAnchor constraintEqualToAnchor:_previewTitle.bottomAnchor constant:2],
        [_previewArtist.leadingAnchor constraintEqualToAnchor:_previewTitle.leadingAnchor],
        [_play.centerYAnchor constraintEqualToAnchor:_cover.centerYAnchor],
        [_play.trailingAnchor constraintEqualToAnchor:_preview.trailingAnchor constant:-16],
        [_play.widthAnchor constraintEqualToConstant:34],
        [_play.heightAnchor constraintEqualToConstant:34],
        [bar.topAnchor constraintEqualToAnchor:_cover.bottomAnchor constant:14],
        [bar.leadingAnchor constraintEqualToAnchor:_preview.leadingAnchor constant:14],
        [bar.trailingAnchor constraintEqualToAnchor:_preview.trailingAnchor constant:-14],
        [bar.heightAnchor constraintEqualToConstant:4],
        [_progress.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [_progress.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [_progress.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [taken.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:5],
        [taken.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [left.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:5],
        [left.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor],
        [taken.bottomAnchor constraintEqualToAnchor:_preview.bottomAnchor constant:-14],
    ]];
    _progressWidth = [_progress.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0];
    _progressWidth.active = YES;
    return _preview;
}

- (UIStackView *)grid {
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 9;
    grid.distribution = UIStackViewDistributionFillEqually;
    return grid;
}

- (UIButton *)cardButton {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1];
    button.layer.cornerRadius = 16;
    button.layer.borderWidth = 1;
    button.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.1].CGColor;
    return button;
}

- (UIView *)dot:(UIColor *)color {
    UIView *dot = [UIView new];
    dot.backgroundColor = color;
    dot.layer.cornerRadius = 8;
    dot.layer.borderWidth = 1;
    dot.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.2].CGColor;
    dot.userInteractionEnabled = NO;
    [dot.widthAnchor constraintEqualToConstant:16].active = YES;
    [dot.heightAnchor constraintEqualToConstant:16].active = YES;
    return dot;
}

- (void)rebuildThemes {
    for (UIView *row in _themeGrid.arrangedSubviews.copy) {
        [_themeGrid removeArrangedSubview:row];
        [row removeFromSuperview];
    }
    NSMutableArray<UIView *> *cards = [NSMutableArray array];
    NSArray<NSDictionary *> *all = themes();
    for (NSUInteger i = 0; i < all.count; i++) {
        NSDictionary *theme = all[i];
        UIButton *card = [self cardButton];
        card.tag = (NSInteger)i;
        [card addTarget:self action:@selector(themeTapped:) forControlEvents:UIControlEventTouchUpInside];
        BOOL selected = !_building
            && [theme[@"accent"] integerValue] == _accent
            && [theme[@"background"] integerValue] == _background
            && [theme[@"font"] integerValue] == _font;
        if (selected) {
            card.layer.borderWidth = 2;
            card.layer.borderColor = SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent).CGColor;
        }
        UIStackView *inside = [UIStackView new];
        inside.axis = UILayoutConstraintAxisVertical;
        inside.spacing = 7;
        inside.alignment = UIStackViewAlignmentLeading;
        inside.userInteractionEnabled = NO;
        inside.translatesAutoresizingMaskIntoConstraints = NO;
        [card addSubview:inside];
        [NSLayoutConstraint activateConstraints:@[
            [inside.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
            [inside.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:10],
            [inside.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-6],
            [inside.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
        ]];
        UIStackView *dots = [UIStackView new];
        dots.axis = UILayoutConstraintAxisHorizontal;
        dots.spacing = 5;
        NSInteger accent = [theme[@"accent"] integerValue];
        [dots addArrangedSubview:[self dot:SGColorRGB(accent < 0 ? SGSpotifyGreen : accent)]];
        [dots addArrangedSubview:[self dot:UIColor.blackColor]];
        [inside addArrangedSubview:dots];
        UILabel *name = [UILabel new];
        name.text = theme[@"name"];
        name.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        name.textColor = UIColor.whiteColor;
        [inside addArrangedSubview:name];
        if ([theme[@"name"] isEqualToString:@"Apple Music"]) {
            // Picking this theme also gives the in-player Apple Music queue; say so on the card.
            UILabel *queue = [UILabel new];
            queue.text = @"NEW QUEUE";
            queue.font = [UIFont systemFontOfSize:8.5 weight:UIFontWeightBold];
            queue.textColor = SGColorRGB(SGAppleMusicRed);
            [inside addArrangedSubview:queue];
        }
        [cards addObject:card];
    }
    UIButton *own = [self cardButton];
    own.tag = -1;
    [own addTarget:self action:@selector(themeTapped:) forControlEvents:UIControlEventTouchUpInside];
    if (_building) {
        own.layer.borderWidth = 2;
        own.layer.borderColor = SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent).CGColor;
    }
    UIStackView *plus = [UIStackView new];
    plus.axis = UILayoutConstraintAxisVertical;
    plus.spacing = 4;
    plus.alignment = UIStackViewAlignmentCenter;
    plus.userInteractionEnabled = NO;
    plus.translatesAutoresizingMaskIntoConstraints = NO;
    [plus addArrangedSubview:SGSymbolView(@"plus", 14, UIImageSymbolWeightSemibold, 18)];
    UILabel *makeOwn = [UILabel new];
    makeOwn.text = @"Make your own";
    makeOwn.textAlignment = NSTextAlignmentCenter;
    makeOwn.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    makeOwn.textColor = UIColor.whiteColor;
    [plus addArrangedSubview:makeOwn];
    [own addSubview:plus];
    [NSLayoutConstraint activateConstraints:@[
        [plus.centerXAnchor constraintEqualToAnchor:own.centerXAnchor],
        [plus.centerYAnchor constraintEqualToAnchor:own.centerYAnchor],
        [plus.leadingAnchor constraintGreaterThanOrEqualToAnchor:own.leadingAnchor constant:4],
        [plus.trailingAnchor constraintLessThanOrEqualToAnchor:own.trailingAnchor constant:-4],
    ]];
    [cards insertObject:own atIndex:MIN((NSUInteger)4, cards.count)];

    for (NSUInteger i = 0; i < cards.count; i += 3) {
        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 9;
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSUInteger j = i; j < MIN(i + 3, cards.count); j++) [row addArrangedSubview:cards[j]];
        [_themeGrid addArrangedSubview:row];
    }
}

- (UIButton *)chip:(NSString *)title selected:(BOOL)selected tag:(NSInteger)tag action:(SEL)action {
    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
    [chip setTitle:title forState:UIControlStateNormal];
    chip.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:selected ? UIFontWeightBold : UIFontWeightRegular];
    [chip setTitleColor:selected ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
    chip.backgroundColor = selected ? SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent)
                                     : [UIColor colorWithWhite:1 alpha:0.08];
    chip.layer.cornerRadius = 14;
    chip.contentEdgeInsets = UIEdgeInsetsMake(6, 12, 6, 12);
    chip.tag = tag;
    [chip addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return chip;
}

- (UIView *)builderCard {
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1];
    card.layer.cornerRadius = 18;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:15],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:15],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-15],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-15],
    ]];
    UILabel *title = [UILabel new];
    title.text = @"Your theme";
    title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    [stack addArrangedSubview:title];

    _nameField = [UITextField new];
    _nameField.placeholder = @"Theme name";
    _nameField.text = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyThemeName];
    _nameField.textColor = UIColor.whiteColor;
    _nameField.font = [UIFont systemFontOfSize:14];
    _nameField.backgroundColor = UIColor.blackColor;
    _nameField.layer.cornerRadius = 12;
    _nameField.layer.borderWidth = 1;
    _nameField.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    _nameField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 13, 1)];
    _nameField.leftViewMode = UITextFieldViewModeAlways;
    [_nameField.heightAnchor constraintEqualToConstant:42].active = YES;
    [stack addArrangedSubview:_nameField];
    [_nameField.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;

    [stack addArrangedSubview:[self fieldLabel:@"Accent"]];
    _swatches = [UIStackView new];
    _swatches.axis = UILayoutConstraintAxisHorizontal;
    _swatches.spacing = 10;
    [stack addArrangedSubview:_swatches];
    [stack addArrangedSubview:[self fieldLabel:@"Background"]];
    _backgroundChips = [UIStackView new];
    _backgroundChips.axis = UILayoutConstraintAxisHorizontal;
    _backgroundChips.spacing = 8;
    [stack addArrangedSubview:_backgroundChips];
    [stack addArrangedSubview:[self fieldLabel:@"Font"]];
    _fontChips = [UIStackView new];
    _fontChips.axis = UILayoutConstraintAxisHorizontal;
    _fontChips.spacing = 8;
    [stack addArrangedSubview:_fontChips];

    UIStackView *actions = [UIStackView new];
    actions.axis = UILayoutConstraintAxisHorizontal;
    actions.spacing = 9;
    actions.distribution = UIStackViewDistributionFillEqually;
    UIButton *save = [UIButton buttonWithType:UIButtonTypeCustom];
    [save setTitle:@"Save theme" forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [save setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    save.layer.cornerRadius = 13;
    save.tag = 100;
    [save addTarget:self action:@selector(saveTheme) forControlEvents:UIControlEventTouchUpInside];
    [save.heightAnchor constraintEqualToConstant:44].active = YES;
    UIButton *share = [UIButton buttonWithType:UIButtonTypeCustom];
    [share setTitle:@"Share code" forState:UIControlStateNormal];
    share.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [share setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    share.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    share.layer.cornerRadius = 13;
    [share addTarget:self action:@selector(shareTheme) forControlEvents:UIControlEventTouchUpInside];
    [actions addArrangedSubview:save];
    [actions addArrangedSubview:share];
    [stack addArrangedSubview:actions];
    [actions.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    return card;
}

- (UILabel *)fieldLabel:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:13];
    label.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    return label;
}

- (void)rebuildBuilder {
    for (UIStackView *row in @[_swatches, _backgroundChips, _fontChips]) {
        for (UIView *view in row.arrangedSubviews.copy) {
            [row removeArrangedSubview:view];
            [view removeFromSuperview];
        }
    }
    for (NSNumber *rgb in @[@0xFF5C8A, @0xBF5AF2, @0xFFD60A, @0x30D158, @0x64D2FF]) {
        UIButton *swatch = [UIButton buttonWithType:UIButtonTypeCustom];
        swatch.backgroundColor = SGColorRGB(rgb.integerValue);
        swatch.layer.cornerRadius = 13;
        if (rgb.integerValue == _accent) {
            swatch.layer.borderWidth = 2;
            swatch.layer.borderColor = UIColor.whiteColor.CGColor;
        }
        swatch.tag = rgb.integerValue;
        [swatch addTarget:self action:@selector(swatchTapped:) forControlEvents:UIControlEventTouchUpInside];
        [swatch.widthAnchor constraintEqualToConstant:26].active = YES;
        [swatch.heightAnchor constraintEqualToConstant:26].active = YES;
        [_swatches addArrangedSubview:swatch];
    }
    UIButton *custom = [UIButton buttonWithType:UIButtonTypeCustom];
    [custom setImage:[UIImage systemImageNamed:@"eyedropper"] forState:UIControlStateNormal];
    custom.tintColor = UIColor.whiteColor;
    custom.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    custom.layer.cornerRadius = 13;
    [custom addTarget:self action:@selector(customAccent) forControlEvents:UIControlEventTouchUpInside];
    [custom.widthAnchor constraintEqualToConstant:26].active = YES;
    [custom.heightAnchor constraintEqualToConstant:26].active = YES;
    [_swatches addArrangedSubview:custom];

    NSArray<NSString *> *backgrounds = @[@"Black", @"Tinted", @"Cover color"];
    for (NSUInteger i = 0; i < backgrounds.count; i++)
        [_backgroundChips addArrangedSubview:[self chip:backgrounds[i] selected:(NSInteger)i == _background
                                                   tag:(NSInteger)i action:@selector(backgroundTapped:)]];
    NSArray<NSArray *> *fonts = @[@[@"Minecraft", @(SGAppFontMinecraft)], @[@"Spotify", @(SGAppFontSpotify)],
                                  @[@"Rounded", @(SGAppFontRounded)], @[@"System", @(SGAppFontSystem)]];
    for (NSArray *font in fonts)
        [_fontChips addArrangedSubview:[self chip:font[0] selected:[font[1] integerValue] == _font
                                              tag:[font[1] integerValue] action:@selector(fontTapped:)]];
    UIButton *save = [_builder viewWithTag:100];
    save.backgroundColor = SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent);
}

#pragma mark - icons

- (NSArray<NSString *> *)alternateIcons {
    NSDictionary *icons = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleIcons"];
    NSDictionary *alternates = [icons isKindOfClass:NSDictionary.class] ? icons[@"CFBundleAlternateIcons"] : nil;
    if (![alternates isKindOfClass:NSDictionary.class]) return @[];
    return [alternates.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

- (UIView *)iconCell:(UIImage *)image title:(NSString *)title selected:(BOOL)selected
              dashed:(BOOL)dashed tag:(NSInteger)tag action:(SEL)action {
    UIStackView *cell = [UIStackView new];
    cell.axis = UILayoutConstraintAxisVertical;
    cell.spacing = 5;
    cell.alignment = UIStackViewAlignmentCenter;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.tag = tag;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.layer.cornerRadius = 15;
    button.clipsToBounds = YES;
    if (image) [button setImage:image forState:UIControlStateNormal];
    button.imageView.contentMode = UIViewContentModeScaleAspectFill;
    if (dashed) {
        UIImageSymbolConfiguration *plus = [UIImageSymbolConfiguration configurationWithPointSize:20
                                                                                           weight:UIImageSymbolWeightRegular];
        [button setImage:[UIImage systemImageNamed:@"plus" withConfiguration:plus] forState:UIControlStateNormal];
        button.tintColor = SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent);
        button.layer.borderWidth = 1.5;
        button.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.3].CGColor;
    } else if (selected) {
        button.layer.borderWidth = 2;
        button.layer.borderColor = SGColorRGB(_accent < 0 ? SGSpotifyGreen : _accent).CGColor;
    }
    [button.widthAnchor constraintEqualToConstant:58].active = YES;
    [button.heightAnchor constraintEqualToConstant:58].active = YES;
    UILabel *label = [UILabel new];
    label.text = title;
    label.font = [UIFont systemFontOfSize:11];
    label.textColor = [UIColor colorWithWhite:1 alpha:0.55];
    [cell addArrangedSubview:button];
    [cell addArrangedSubview:label];
    return cell;
}

- (void)rebuildIcons {
    for (UIView *view in _iconRow.arrangedSubviews.copy) {
        [_iconRow removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    NSString *current = UIApplication.sharedApplication.alternateIconName;
    UIImage *primary = [UIImage imageNamed:@"AppIcon60x60"] ?: [UIImage imageNamed:@"AppIcon"];
    [_iconRow addArrangedSubview:[self iconCell:primary title:@"Spotify" selected:current == nil
                                         dashed:NO tag:-1 action:@selector(iconTapped:)]];
    NSArray<NSString *> *names = [self alternateIcons];
    for (NSUInteger i = 0; i < names.count; i++) {
        NSString *name = names[i];
        UIImage *image = [UIImage imageNamed:name] ?: [UIImage imageNamed:[name stringByAppendingString:@"@3x"]];
        [_iconRow addArrangedSubview:[self iconCell:image
                                              title:[name stringByReplacingOccurrencesOfString:@"_" withString:@" "]
                                           selected:[current isEqualToString:name]
                                             dashed:NO tag:(NSInteger)i action:@selector(iconTapped:)]];
    }
    UIImage *yours = [UIImage imageWithContentsOfFile:customIconURL().path];
    if (yours)
        [_iconRow addArrangedSubview:[self iconCell:yours title:@"Yours" selected:NO
                                             dashed:NO tag:-2 action:@selector(iconTapped:)]];
    [_iconRow addArrangedSubview:[self iconCell:nil title:@"Add photo" selected:NO
                                         dashed:YES tag:-3 action:@selector(iconTapped:)]];
    UIView *spacer = [UIView new];
    [_iconRow addArrangedSubview:spacer];
}

#pragma mark - actions

- (void)apply {
    SGSetInt(SGRKeyAccent, _accent);
    if (_accent >= 0) SGSetInt(SGRKeyAccentCustom, _accent);
    SGSetInt(SGRKeyThemeBackground, _background);
    SGSetInt(SGKeyAppFont, _font);
}

// A preset applies its keys at once, but the full look lands after a restart (the note under
// the preview says so), so picking one offers the restart like every other such change: through
// the page's own once-per-visit offer where the header sits on one, so a row flip and a theme
// pick on the same visit do not nag twice.
- (void)offerRestartFor:(NSString *)title {
    for (UIResponder *responder = self; responder; responder = responder.nextResponder) {
        if ([responder isKindOfClass:SGModPage.class]) {
            [(SGModPage *)responder noteRestartChange:title];
            return;
        }
    }
    if (_restartPrompted) return;
    _restartPrompted = YES;
    SGPresentRestartPrompt(SGTopController(), title);
}

- (void)themeTapped:(UIButton *)sender {
    if (sender.tag < 0) {
        _building = !_building;
        _builder.hidden = !_building;
        [self rebuildThemes];
        [self relayout];
        return;
    }
    NSDictionary *theme = themes()[(NSUInteger)sender.tag];
    // Against what is stored, not the builder's preview: the preview moves the ivars alone.
    BOOL changed = [theme[@"accent"] integerValue] != SGInt(SGRKeyAccent, SGRDefaultAccent)
        || [theme[@"background"] integerValue] != SGInt(SGRKeyThemeBackground, 0)
        || [theme[@"font"] integerValue] != SGAppFontChosen();
    _accent = [theme[@"accent"] integerValue];
    _background = [theme[@"background"] integerValue];
    _font = [theme[@"font"] integerValue];
    _building = NO;
    _builder.hidden = YES;
    [self apply];
    [NSUserDefaults.standardUserDefaults setObject:theme[@"name"] forKey:SGRKeyThemeName];
    _nameField.text = theme[@"name"];
    [self refreshAll];
    [self relayout];
    if (changed) [self offerRestartFor:theme[@"name"]];
}

- (void)swatchTapped:(UIButton *)sender {
    _accent = sender.tag;
    [self refreshAll];
}

- (void)customAccent {
    SGPickColor(@"Accent color", _accent < 0 ? SGSpotifyGreen : _accent, ^(NSInteger rgb) {
        self->_accent = rgb;
        [self refreshAll];
    });
}

- (void)backgroundTapped:(UIButton *)sender {
    _background = sender.tag;
    [self refreshAll];
}

- (void)fontTapped:(UIButton *)sender {
    _font = sender.tag;
    [self refreshAll];
}

- (NSString *)themeCode {
    NSString *name = _nameField.text.length ? _nameField.text : @"My theme";
    return [NSString stringWithFormat:@"vitrine-theme:v1:%@:%06lX:%ld:%ld",
            name, (long)(_accent < 0 ? SGSpotifyGreen : _accent), (long)_background, (long)_font];
}

- (void)saveTheme {
    _restartPrompted = YES;   // its own alert below is this visit's restart offer
    [self endEditing:YES];
    [self apply];
    NSString *name = _nameField.text.length ? _nameField.text : @"My theme";
    [NSUserDefaults.standardUserDefaults setObject:name forKey:SGRKeyThemeName];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Theme saved"
        message:[NSString stringWithFormat:@"%@ applies after restarting Spotify.", name]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Restart now" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) { SGRestartSpotify(); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

- (void)shareTheme {
    NSString *code = [self themeCode];
    UIPasteboard.generalPasteboard.string = code;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[code]
                                                                      applicationActivities:nil];
    [SGTopController() presentViewController:share animated:YES completion:nil];
}

- (void)iconTapped:(UIButton *)sender {
    if (sender.tag == -3) {
        UIImagePickerController *picker = [UIImagePickerController new];
        picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        picker.delegate = self;
        [SGTopController() presentViewController:picker animated:YES completion:nil];
        return;
    }
    if (sender.tag == -2) {
        [self noteCustomIcon];
        return;
    }
    NSString *name = sender.tag < 0 ? nil : [self alternateIcons][(NSUInteger)sender.tag];
    [UIApplication.sharedApplication setAlternateIconName:name completionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"The icon did not change"
                    message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                [SGTopController() presentViewController:alert animated:YES completion:nil];
            }
            [self rebuildIcons];
        });
    }];
}

- (void)noteCustomIcon {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Your icon is saved"
        message:@"iOS only switches between icons baked into the app, so yours joins the list in the next IPA build."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
        didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!image) return;
    // Square-cropped at 1024, the size the build pipeline scales alternate icons from.
    CGFloat side = MIN(image.size.width, image.size.height);
    CGRect crop = CGRectMake((image.size.width - side) / 2, (image.size.height - side) / 2, side, side);
    CGImageRef cropped = CGImageCreateWithImageInRect(image.CGImage, crop);
    UIImage *square = [UIImage imageWithCGImage:cropped scale:1 orientation:image.imageOrientation];
    CGImageRelease(cropped);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1024, 1024), YES, 1);
    [square drawInRect:CGRectMake(0, 0, 1024, 1024)];
    UIImage *icon = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSURL *url = customIconURL();
    [NSFileManager.defaultManager createDirectoryAtURL:url.URLByDeletingLastPathComponent
                           withIntermediateDirectories:YES attributes:nil error:nil];
    [UIImagePNGRepresentation(icon) writeToURL:url atomically:YES];
    [self rebuildIcons];
    [self relayout];
    [self noteCustomIcon];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - preview

- (UIFont *)previewFont {
    switch (_font) {
        case SGAppFontMinecraft: {
            NSString *family = SGRegisterMinecraftFont();
            UIFont *font = family ? [UIFont fontWithName:family size:16] : nil;
            return font ?: [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
        }
        case SGAppFontRounded: {
            UIFontDescriptor *descriptor = [[UIFontDescriptor preferredFontDescriptorWithTextStyle:UIFontTextStyleBody]
                fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
            return [UIFont fontWithDescriptor:descriptor size:16];
        }
        case SGAppFontMono:
            return [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightBold];
        default:
            return [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    }
}

// The preview shows the song actually playing (or paused), never a sample: title, artist and cover
// from the player state, progress and the play glyph following it while the page is open. With no
// track it says Nothing playing over a note placeholder.
- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self reloadPreviewTrack];
}

- (void)playerStateDidReport:(SPTPlayerState *)state {
    [self refreshPreviewProgress:state];
}

- (NSString *)previewTime:(double)seconds {
    if (!(seconds > 0)) seconds = 0;
    NSInteger total = (NSInteger)seconds;
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)refreshPreviewProgress:(SPTPlayerState *)state {
    SGShownTrack *shown = SGShownTrackNow();
    BOOL live = shown.current && state.duration > 0;
    double share = live ? MIN(1, MAX(0, state.position / state.duration)) : 0;
    // The multiplier is baked into the constraint, so a new one replaces it when the share moves.
    if (fabs(_progressWidth.multiplier - share) > 0.001) {
        UIView *bar = _progress.superview;
        _progressWidth.active = NO;
        _progressWidth = [_progress.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:share];
        _progressWidth.active = YES;
    }
    _previewTaken.text = [self previewTime:live ? state.position : 0];
    _previewLeft.text = [@"-" stringByAppendingString:[self previewTime:live ? state.duration - state.position : 0]];
    BOOL playing = shown.current && state.isPlaying && !state.isPaused;
    _playGlyph.image = [UIImage systemImageNamed:playing ? @"pause.fill" : @"play.fill"
                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13
                                                                                                   weight:UIImageSymbolWeightBold]];
    _playGlyph.frame = CGRectMake(playing ? 0 : 1, 0, 34, 34);
}

- (void)reloadPreviewTrack {
    SGShownTrack *shown = SGShownTrackNow();
    if (!shown.current) {
        _previewTrackURI = nil;
        _previewTitle.text = @"Nothing playing";
        _previewArtist.text = @"Play a song and it shows here";
        _coverImage.image = nil;
        _coverPlaceholder.hidden = NO;
        [self refreshPreviewProgress:SGPlayerState()];
        return;
    }
    _previewTitle.text = shown.title ?: @"Nothing playing";
    _previewArtist.text = shown.artist ?: @"";
    if (![_previewTrackURI isEqualToString:shown.uri]) {
        _previewTrackURI = shown.uri;
        _coverImage.image = nil;
        _coverPlaceholder.hidden = NO;
        NSString *uri = shown.uri;
        __weak SGRAppearanceHeaderView *weakSelf = self;
        SGShownTrackArtwork(shown, ^(UIImage *image) {
            SGRAppearanceHeaderView *header = weakSelf;
            if (!header || ![header->_previewTrackURI isEqualToString:uri]) return;
            header->_coverImage.image = image;
            header->_coverPlaceholder.hidden = image != nil;
        });
    }
    [self refreshPreviewProgress:SGPlayerState()];
}

- (void)refreshPreview {
    NSInteger accent = _accent < 0 ? SGSpotifyGreen : _accent;
    // The chosen app background shows in the preview card itself, live.
    _previewBackground.frame = _preview.bounds;
    _previewBackground.hidden = !SGRBackgroundOn();
    [_previewBackground refresh];
    _preview.backgroundColor = _background == 0 ? [UIColor colorWithWhite:0.05 alpha:1]
                                                  : darkened(accent, _background == 1 ? 0.16 : 0.3);
    _cover.backgroundColor = darkened(accent, 0.65);
    _play.backgroundColor = SGColorRGB(accent);
    _progress.backgroundColor = SGColorRGB(accent);
    _previewTitle.font = [self previewFont];
}

- (void)refreshAll {
    [self refreshPreview];
    [self rebuildThemes];
    [self rebuildBuilder];
    [self rebuildIcons];
}

@end

UIView *SGRAppearanceHeader(void) {
    return [SGRAppearanceHeaderView new];
}

// The rows under the header: the accent in effect, which opens the picker, the corner radius,
// the row cover size, haptics and its strength, and the plain checkmark.
// The theme grid above replaces the old preset menu; a color picked here is the custom one.
NSArray<SGModRow *> *SGRAppearanceRows(void) {
    SGModRow *colour = SGStatActionRow(@"Accent color", @"Pick any color", ^NSString *{
        return [NSString stringWithFormat:@"#%06lX", (long)SGRAccentRGB()];
    }, ^{
        SGPickColor(@"Accent color", SGRAccentRGB(), ^(NSInteger rgb) {
            SGSetInt(SGRKeyAccent, rgb);
            SGSetInt(SGRKeyAccentCustom, rgb);
            SGPresentRestartPrompt(SGTopController(), @"Accent color");
        });
    });
    colour.swatch = ^UIColor *{ return SGColorRGB(SGRAccentRGB()); };
    // The corner radius of the redesign's cards, its covers and rows keeping their share of it
    // (SGRTokens.h). The tokens read it as screens lay out; the restart is offered for the views
    // already standing, so the row does not claim to apply at once.
    SGModRow *radius = SGSliderRow(@"Corner radius", @"Cards, covers and rows; 16 as shipped, 0 square",
                                   0, 28, 1,
                                   ^double { return SGRCornerRadius(); },
                                   ^(double value) { SGSetInt(SGRKeyCornerRadius, (NSInteger)value); },
                                   ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f pt", value]; });
    radius.isNew = YES;
    SGModRow *cover = SGChoiceRow(@"Cover size", @"The cover in a list row, in Search, Library, Queue and on an artist's page",
                                  SGRKeyCoverSize, @[@"Small", @"Medium", @"Large"], 1);
    cover.choiceNotes = @[@"A step smaller than shipped", @"As shipped", @"A step larger than shipped"];
    cover.isNew = YES;
    // Covers (SGRArtwork.h): quality is how large a copy is fetched for where a cover
    // is drawn, style is its shape. Both read as rows lay out; restart offered for
    // covers already standing.
    SGModRow *coverQuality = SGChoiceRow(@"Cover quality", @"How sharp covers are in Library, Search and lists",
                                         SGRKeyCoverQuality, @[@"Standard", @"High", @"Max"], 1);
    coverQuality.choiceNotes = @[@"Only clearly-too-small covers upgraded, saves data",
                                 @"Largest copy where a cover is drawn larger than loaded",
                                 @"Always the largest copy Spotify serves, uses more data"];
    coverQuality.isNew = YES;
    SGModRow *coverStyle = SGChoiceRow(@"Cover style", @"The shape of covers in Library, Search and lists",
                                       SGRKeyCoverStyle, @[@"Rounded", @"Square", @"Circle", @"Card", @"Minimal"], 0);
    coverStyle.choiceNotes = @[@"Corner radius setting, as shipped", @"Sharp corners", @"Round like an artist picture",
                               @"Border and shadow", @"Flat, small radius, no border"];
    coverStyle.isNew = YES;
    SGModRow *coverBorder = SGOptionRow(@"Cover border", @"A hairline edge around every cover", SGRKeyCoverBorder);
    coverBorder.isNew = YES;
    SGModRow *coverShadow = SGOptionRow(@"Cover shadow", @"A soft shadow under every cover", SGRKeyCoverShadow);
    coverShadow.isNew = YES;
    // Row size scales a list row whole -- cover, title, subtitle, padding -- in the mod menus
    // and across the redesign's lists (Settings/SGPageStyle.h, Kit/SGRModMenuRows.x). 110 as
    // shipped now, a step bigger than the menus were. Read as rows lay out; restart offered
    // for the rows already standing.
    SGModRow *rowSize = SGSliderRow(@"Row size", @"Cover, text and padding in list rows and menus",
                                    80, 140, 5,
                                    ^double { return SGRowSizeScale() * 100; },
                                    ^(double value) { SGSetInt(SGKeyRowSize, (NSInteger)value); },
                                    ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f%%", value]; });
    rowSize.isNew = YES;
    SGModRow *modRows = SGSwitchRow(@"Mod menu rows", @"List rows as grouped cards, like the mod menus", SGKeyModMenuRows);
    modRows.isNew = YES;
    // Font size: text only, composing with Row size under a clamp (SGTextScale), read as rows
    // and menus lay out; the restart is offered for what is already standing.
    SGModRow *fontSize = SGSliderRow(@"Font size", @"Text in menus and list rows, with Row size",
                                     80, 130, 5,
                                     ^double { return SGFontSizeScale() * 100; },
                                     ^(double value) { SGSetInt(SGKeyFontSize, (NSInteger)value); },
                                     ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f%%", value]; });
    fontSize.isNew = YES;
    // Glass blur: tab bar, mini player and sticky headers; glass shapes remake as they lay out.
    SGModRow *glassBlur = SGChoiceRow(@"Glass blur", @"The tab bar, mini player and sticky headers",
                                      SGRKeyGlassBlur, @[@"Light", @"Medium", @"Strong"], 1);
    glassBlur.choiceNotes = @[@"Clearer glass", @"As shipped", @"Frostier, text easier over art"];
    glassBlur.isNew = YES;
    SGModRow *skeleton = SGSwitchRow(@"Loading skeleton",
                                     @"Shimmer placeholders while Home, Library and Search load, and a clean empty state",
                                     SGRKeyLoadingSkeleton);
    skeleton.appliesAtOnce = YES;
    skeleton.isNew = YES;
    SGModRow *animated = SGSwitchRow(@"Animated covers everywhere",
                                     @"The playing song's cover moves in the mini player and lists",
                                     SGRKeyAnimatedCoversEverywhere);
    animated.appliesAtOnce = YES;
    animated.isNew = YES;
    // Tap feedback on the redesign's buttons, rows and tab bar (SGRHaptics.h), read on every
    // tap: both rows apply at once, and a strength pick is felt as it is made.
    SGModRow *haptics = SGSwitchRow(@"Haptics", @"A tap on buttons, rows and the tab bar", SGRKeyHaptics);
    haptics.appliesAtOnce = YES;
    haptics.isNew = YES;
    SGModRow *strength = SGChoiceRow(@"Haptic strength", nil, SGRKeyHapticsStrength,
                                     @[@"Light", @"Medium", @"Strong"], 0);
    strength.waitsOn = SGRKeyHaptics;
    strength.appliesAtOnce = YES;
    strength.isNew = YES;
    strength.chosen = ^(NSInteger index) { SGRTapHaptic(); };
    return @[
        SGWithSymbol(colour, @"eyedropper"),
        SGWithTile(radius, @"rectangle.roundedtop", UIColor.systemPinkColor),
        SGWithTile(cover, @"photo.on.rectangle", UIColor.systemPinkColor),
        SGWithTile(coverQuality, @"sparkles", UIColor.systemPinkColor),
        SGWithTile(coverStyle, @"rectangle.on.rectangle.angled", UIColor.systemPinkColor),
        SGWithTile(coverBorder, @"square.dashed", UIColor.systemPinkColor),
        SGWithTile(coverShadow, @"shadow", UIColor.systemPinkColor),
        SGWithTile(rowSize, @"textformat.size", UIColor.systemPinkColor),
        SGWithTile(modRows, @"rectangle.stack.fill", UIColor.systemPinkColor),
        SGRBackgroundRow(),
        SGWithTile(fontSize, @"textformat", UIColor.systemPinkColor),
        SGWithTile(glassBlur, @"circle.lefthalf.filled", UIColor.systemPinkColor),
        SGWithTile(skeleton, @"rectangle.stack", UIColor.systemPinkColor),
        SGWithTile(animated, @"play.rectangle.on.rectangle", UIColor.systemPinkColor),
        SGWithTile(haptics, @"hand.tap", UIColor.systemPinkColor),
        SGWithTile(strength, @"waveform", UIColor.systemPinkColor),
        SGWithSymbol(SGOptionRow(@"Plain checkmark", @"A saved song's tick without its circle, in the accent", SGRKeyPlainCheck), @"checkmark"),
        SGTopEdgeRow(SGRKeyTopEdge),
    ];
}
