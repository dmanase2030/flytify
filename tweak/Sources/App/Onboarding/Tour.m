#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Onboarding.h"
#import "App/About/About.h"
#import "App/Pages.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Redesigned/Lyrics/LyricsLook.h"
#import "Redesigned/Player/Player.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "SGSavedSongs.h"
#import "Redesigned/Kit/SGRBackground.h"
#import "Redesigned/Kit/SGRArtwork.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
#import "Shared/Fonts/Fonts.h"

static const CGFloat kMargin = 24;
static const CGFloat kCardRadius = 22;

#pragma mark - glass

// A view whose glass pane follows its bounds; the panes in SGGlass.m are laid out by their hosts.
@interface SGGlassView : UIView
@property (nonatomic) CGFloat radius;
@property (nonatomic) BOOL capsule;
@end

@implementation SGGlassView
static char kPaneKey;
- (void)layoutSubviews {
    [super layoutSubviews];
    UIVisualEffectView *pane = SGGlassFor(self, &kPaneKey);
    pane.frame = self.bounds;
    SGShapeGlass(pane, self.radius, self.capsule);
}
@end

UIButton *SGOnboardingButton(NSString *title) {
    UIButtonConfiguration *config;
    if (@available(iOS 26.0, *)) config = [UIButtonConfiguration prominentGlassButtonConfiguration];
    else config = [UIButtonConfiguration filledButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseBackgroundColor = SGGreen();
    config.baseForegroundColor = SGOnAccent();
    config.contentInsets = NSDirectionalEdgeInsetsMake(15, 20, 15, 20);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]}];
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    return button;
}

#pragma mark - the choice

// A card's row: a symbol on a dim square, a name over a line of small gray text, and an accessory at the end.
static UIStackView *cardRow(NSString *symbol, NSString *title, NSString *subtitle, UIView *accessory) {
    UIImageView *icon = SGSymbolView(symbol, 17, UIImageSymbolWeightSemibold, 36);
    icon.tintColor = UIColor.whiteColor;
    icon.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    icon.layer.cornerRadius = 10;
    icon.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *name = [UILabel new];
    name.text = title;
    name.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    name.textColor = UIColor.whiteColor;
    UILabel *line = [UILabel new];
    line.text = subtitle;
    line.font = [UIFont systemFontOfSize:13];
    line.textColor = SGGrey();
    line.numberOfLines = 0;
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[name, line]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:accessory ? @[icon, text, accessory] : @[icon, text]];
    row.alignment = accessory ? UIStackViewAlignmentCenter : UIStackViewAlignmentTop;
    row.spacing = 14;
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    [text setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh - 1 forAxis:UILayoutConstraintAxisHorizontal];
    [NSLayoutConstraint activateConstraints:@[
        [icon.widthAnchor constraintEqualToConstant:36],
        [icon.heightAnchor constraintEqualToConstant:36],
    ]];
    return row;
}

// A glass card of rows, in the look cards' shape, that only points somewhere: the tips at the end of the tour.
static UIView *tipsCard(NSArray<UIView *> *rows) {
    SGGlassView *card = [SGGlassView new];
    card.radius = kCardRadius;
    card.clipsToBounds = YES;
    card.layer.cornerRadius = kCardRadius;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:rows];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 16;
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [column.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [column.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [column.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [column.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return card;
}

// One of the two looks, as a glass card: symbol, name, a line on what it brings, and a check
// when it is the one picked. With an accessory instead, the card is a row for it (the ads switch).
@interface SGLookCard : UIControl
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle;
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle accessory:(UIView *)accessory;
@end

@implementation SGLookCard {
    SGGlassView *_glass;
    UIImageView *_check;
}

- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle {
    return [self initWithSymbol:symbol title:title subtitle:subtitle accessory:nil];
}

- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle accessory:(UIView *)accessory {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    if (!accessory) _check = SGSymbolView(@"circle", 22, UIImageSymbolWeightRegular, 26);
    UIStackView *row = cardRow(symbol, title, subtitle, accessory ?: _check);
    row.userInteractionEnabled = NO;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    _glass = [SGGlassView new];
    _glass.radius = kCardRadius;
    _glass.userInteractionEnabled = NO;
    _glass.translatesAutoresizingMaskIntoConstraints = NO;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = kCardRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderColor = SGGreen().CGColor;
    [self addSubview:_glass];
    [self addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [_glass.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_glass.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_glass.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_glass.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
        [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16],
    ]];
    return self;
}

- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    _check.image = [UIImage systemImageNamed:selected ? @"checkmark.circle.fill" : @"circle"
                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular]];
    _check.tintColor = selected ? SGGreen() : SGGrey();
    self.layer.borderWidth = selected ? 2 : 0;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

@end

#pragma mark - the logo

// Vitrine's icon in live glass: reeds of glass over a warm glow, the shop window of icons/Vitrine.png.
// The tour opens on it, each reed flying in and landing beside the last, before the page comes in
// under it. Glass shows and hides by its effect, never by an alpha (Redesigned/Kit/SGRGlass.h).
@interface SGTourLogo : UIView
// The state before the landing: the frame alone, no glass, no glow, the reeds out of place.
- (void)prepare;
// Plays the landing, then runs `landed` as the last reed starts to settle; under Reduce Motion the reeds
// and the glow fade in where they are.
- (void)landThen:(void (^)(void))landed;
@end

@implementation SGTourLogo {
    CAGradientLayer *_glow;
    UIView *_pane;
    NSArray<UIVisualEffectView *> *_reeds;
    NSArray<CAGradientLayer *> *_flutes;
}

static const NSUInteger kReeds = 5;

// Clear glass, the style for what sits over something bright, so the glow keeps its light through it.
static UIVisualEffect *reedEffect(void) {
    Class glass = NSClassFromString(@"UIGlassEffect");
    if ([glass respondsToSelector:@selector(effectWithStyle:)]) return [glass effectWithStyle:1];
    return SGGlassEffect();
}
static const CGFloat kLogoRadius = 22;

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Flytify";
    self.accessibilityTraits = UIAccessibilityTraitImage;

    _pane = [UIView new];
    _pane.clipsToBounds = YES;
    _pane.layer.cornerRadius = kLogoRadius;
    _pane.layer.cornerCurve = kCACornerCurveContinuous;
    _pane.layer.borderWidth = 1;
    _pane.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.28].CGColor;
    [self addSubview:_pane];

    // The icon's palette: a light core going to Apple Music red, then violet, then the dark around it.
    _glow = [CAGradientLayer layer];
    _glow.type = kCAGradientLayerRadial;
    _glow.colors = @[(id)[UIColor colorWithRed:1 green:0.93 blue:0.9 alpha:1].CGColor,
                     (id)[UIColor colorWithRed:0.98 green:0.18 blue:0.28 alpha:1].CGColor,
                     (id)[UIColor colorWithRed:0.55 green:0.2 blue:0.85 alpha:1].CGColor,
                     (id)[UIColor colorWithRed:0.08 green:0.04 blue:0.1 alpha:1].CGColor];
    _glow.locations = @[@0, @0.35, @0.7, @1];
    _glow.startPoint = CGPointMake(0.45, 0.5);
    _glow.endPoint = CGPointMake(1.05, 1.1);
    [_pane.layer addSublayer:_glow];

    // Each reed is a flute: shade where its curve turns away on the right, a line of light on the left.
    NSMutableArray<UIVisualEffectView *> *reeds = [NSMutableArray array];
    NSMutableArray<CAGradientLayer *> *flutes = [NSMutableArray array];
    for (NSUInteger i = 0; i < kReeds; i++) {
        UIVisualEffectView *reed = [[UIVisualEffectView alloc] initWithEffect:reedEffect()];
        reed.userInteractionEnabled = NO;
        reed.clipsToBounds = YES;
        CAGradientLayer *flute = [CAGradientLayer layer];
        flute.startPoint = CGPointMake(0, 0.5);
        flute.endPoint = CGPointMake(1, 0.5);
        flute.colors = @[(id)[UIColor colorWithWhite:1 alpha:0].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.45].CGColor,
                         (id)[UIColor colorWithWhite:1 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0].CGColor,
                         (id)[UIColor colorWithWhite:0 alpha:0.35].CGColor];
        flute.locations = @[@0.08, @0.16, @0.3, @0.6, @1];
        [reed.contentView.layer addSublayer:flute];
        [flutes addObject:flute];
        [_pane addSubview:reed];
        [reeds addObject:reed];
    }
    _reeds = reeds;
    _flutes = flutes;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _pane.frame = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _glow.frame = _pane.bounds;
    CGFloat width = self.bounds.size.width / kReeds, height = self.bounds.size.height;
    for (NSUInteger i = 0; i < kReeds; i++) {
        UIVisualEffectView *reed = _reeds[i];
        // Frames are laid out under the identity transform the landing ends on.
        CGAffineTransform transform = reed.transform;
        reed.transform = CGAffineTransformIdentity;
        reed.frame = CGRectMake(i * width, 0, width, height);
        reed.transform = transform;
        _flutes[i].frame = reed.bounds;
    }
    [CATransaction commit];
}

- (void)prepare {
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    _glow.opacity = 0;
    for (NSUInteger i = 0; i < kReeds; i++) {
        _reeds[i].effect = nil;
        _reeds[i].contentView.alpha = 0;
        // Alternate reeds come from above and below, the middle one from furthest, so the pane closes
        // on itself rather than sliding in from one side.
        CGFloat from = (i % 2 ? -1 : 1) * (28 + 10 * (CGFloat)(2 - labs((long)i - 2)));
        if (!reduce) _reeds[i].transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, from), 0.94, 0.94);
    }
}

- (void)landThen:(void (^)(void))landed {
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();

    CABasicAnimation *glow = [CABasicAnimation animationWithKeyPath:@"opacity"];
    glow.fromValue = @0;
    glow.toValue = @1;
    glow.duration = 0.5;
    glow.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.23 :1 :0.32 :1];
    _glow.opacity = 1;
    [_glow addAnimation:glow forKey:@"in"];

    if (reduce) {
        [UIView animateWithDuration:0.3 animations:^{
            for (UIVisualEffectView *reed in self->_reeds) {
                reed.effect = reedEffect();
                reed.contentView.alpha = 1;
            }
        }];
        if (landed) landed();
        return;
    }
    // A landing has a little give: damping 0.8, the reeds 50 ms apart.
    const NSTimeInterval stagger = 0.05, flight = 0.55;
    for (NSUInteger i = 0; i < kReeds; i++) {
        UIVisualEffectView *reed = _reeds[i];
        UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:flight dampingRatio:0.8 animations:^{
            reed.transform = CGAffineTransformIdentity;
            reed.effect = reedEffect();
            reed.contentView.alpha = 1;
        }];
        [animator startAnimationAfterDelay:0.1 + i * stagger];
    }
    if (landed) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.1 + (kReeds - 1) * stagger + flight * 0.5) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), landed);
    }
}

@end

#pragma mark - the setup

// The first-launch setup, five steps in flat black with one pink accent, the mockup Dieu approved:
// Welcome, Pick your look (with the No ads switch), Make it yours (theme, accent and lyrics text
// style under a live preview card), Lock screen & player, and a Done summary in grouped sections
// ending in the restart offer. Skip sits on every step and swipe-down skips too: picks already
// made stay, nothing else changes. Shown once; an install that had the old tour never sees it
// (Onboarding.x marks it seen), and Mod > Replay setup brings it back.
@interface SGOnboardingController : UIViewController <UIAdaptivePresentationControllerDelegate>
@end

// A symbol and a line of small gray text, the note under a card.
static UIStackView *noteLine(UIImageView *icon, UILabel *text) {
    text.font = [UIFont systemFontOfSize:13];
    text.textColor = SGGrey();
    text.numberOfLines = 0;
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[icon, text]];
    line.alignment = UIStackViewAlignmentTop;
    line.spacing = 10;
    return line;
}

// The three switches at the top of the Premium, ads & privacy page, which the No ads card sets together.
static NSArray<NSString *> *adKeys(void) {
    return @[SGKeyHideAds, SGKeyHideUpsells, SGKeyFakePremium];
}

// Spoof Premium is on unless it was turned off, the other two off unless turned on, so each is asked
// the way its own page asks it.
static BOOL switchOn(NSString *key) {
    return [key isEqualToString:SGKeyFakePremium] ? SGFakePremiumOn() : SGHidden(key);
}

static BOOL adFree(void) {
    for (NSString *key in adKeys()) if (!switchOn(key)) return NO;
    return YES;
}

static UIColor *setupPink(void) { return SGColorRGB(0xFF5C8A); }

static UILabel *setupLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

static UILabel *setupHeading(NSString *text) {
    return setupLabel(text, 30, UIFontWeightBold, UIColor.whiteColor);
}

static UILabel *setupEyebrow(NSString *text) {
    UILabel *label = setupLabel(text, 11, UIFontWeightBold, setupPink());
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

static UILabel *setupSectionTitle(NSString *text) {
    return setupLabel(text, 11, UIFontWeightBold, [UIColor colorWithWhite:1 alpha:0.45]);
}

// A flat dark card holding a vertical stack, the shape of every grouped block in the setup.
static UIView *setupCard(NSArray<UIView *> *rows, CGFloat spacing) {
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:0.086 alpha:1];   // #161618
    card.layer.cornerRadius = 20;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:rows];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = spacing;
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [column.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [column.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [column.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [column.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return card;
}

@implementation SGOnboardingController {
    NSInteger _step;
    UIStackView *_column;
    UIScrollView *_scroll;
    UIButton *_primary, *_secondary, *_skip, *_back;
    UILabel *_footer;
    NSArray<UIView *> *_dots;
    NSArray<NSLayoutConstraint *> *_dotWidths;
    // Pick your look
    SGTourLogo *_logo;
    SGLookCard *_redesigned, *_legacy, *_adsCard;
    UISwitch *_ads;
    UIView *_splitTip;
    UILabel *_lyricsTip;
    UIView *_note;
    UIImageView *_noteIcon;
    UILabel *_noteText;
    UIButton *_report;
    BOOL _landed;
    // Make it yours
    NSInteger _themeIndex;          // -1: no preset picked this run
    NSInteger _accent;              // 0xRRGGBB in effect, for the preview
    BOOL _lookChanged;              // theme or accent picked, so the full look waits for a restart
    NSArray<UIButton *> *_themeChips, *_accentDots, *_styleChips, *_designChips;
    UIView *_previewCover, *_previewProgress, *_previewPlay;
    UILabel *_previewLyric;
    // Lock screen & player
    NSInteger _design;
    UISwitch *_shuffle;
    BOOL _shuffleWas;
    UIView *_lockCover;
    UILabel *_lockLyric, *_lockStyle;
    // Done
    UIStackView *_summary;
    // V2: the user's own songs, harvested at open, and the loading screen over step one
    NSArray<SGSetupSong *> *_songs;
    UIView *_loading;
    NSArray<UIView *> *_eqBars;
    UIView *_loadingBar;
    BOOL _loadingDone;
    // V2 picks
    NSArray<UIButton *> *_topEdgeChips, *_backgroundChips, *_coverChips, *_fontChips, *_barChips;
    UISwitch *_autoAccent;
    BOOL _fontChanged, _topEdgeChanged;
    UIImageView *_previewCoverImage, *_lockCoverImage;
}

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    // A sheet, so swipe-down skips the way the Skip button does.
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        self.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
        self.sheetPresentationController.prefersGrabberVisible = YES;
    }
    SGPresentDark(self);
    _themeIndex = -1;
    _accent = SGInt(SGRKeyAccent, SGRDefaultAccent);
    if (_accent < 0) _accent = SGSpotifyGreen;
    _design = SGInt(SGKeyLockScreenLyricsDesign, 0);
    _shuffleWas = SGFlag(SGRKeyPlayerBackgroundShuffle, NO);
    // The user's own saved and most-played songs, harvested once here (bounded, guarded);
    // every preview below is built around them, sample set only for an empty library.
    _songs = SGSetupSongsHarvest(SGTopController().view);
    return self;
}

#pragma mark pieces

- (UIButton *)chip:(NSString *)title tag:(NSInteger)tag action:(SEL)action {
    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
    chip.tag = tag;
    chip.layer.cornerRadius = 999;
    chip.layer.borderWidth = 1;
    chip.contentEdgeInsets = UIEdgeInsetsMake(9, 14, 9, 14);
    [chip setTitle:title forState:UIControlStateNormal];
    chip.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [chip addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    chip.accessibilityLabel = title;
    return chip;
}

- (void)styleChips:(NSArray<UIButton *> *)chips selected:(NSInteger)selected {
    for (UIButton *chip in chips) {
        BOOL on = chip.tag == selected;
        chip.backgroundColor = on ? setupPink() : [UIColor colorWithWhite:0.11 alpha:1];
        chip.layer.borderColor = (on ? setupPink() : [UIColor colorWithWhite:1 alpha:0.14]).CGColor;
        [chip setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        chip.accessibilityTraits = on ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}

// Chips wrapped in rows of three, left aligned, the way the mockup lays its pickers out.
- (UIStackView *)chipRows:(NSArray<UIButton *> *)chips {
    UIStackView *rows = [UIStackView new];
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentLeading;
    rows.spacing = 8;
    for (NSUInteger i = 0; i < chips.count; i += 3) {
        NSUInteger end = MIN(i + 3, chips.count);
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:[chips subarrayWithRange:NSMakeRange(i, end - i)]];
        row.spacing = 8;
        [rows addArrangedSubview:row];
    }
    return rows;
}

- (UIView *)noteView {
    _noteIcon = SGSymbolView(@"info.circle.fill", 15, UIImageSymbolWeightSemibold, 22);
    _noteText = [UILabel new];
    UIStackView *line = noteLine(_noteIcon, _noteText);

    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.contentInsets = NSDirectionalEdgeInsetsMake(4, 32, 4, 0);
    config.baseForegroundColor = SGGreen();
    config.attributedTitle = [[NSAttributedString alloc] initWithString:@"Report a bug" attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]}];
    _report = [UIButton buttonWithConfiguration:config primaryAction:[UIAction actionWithHandler:^(UIAction *action) {
        SGOpenURL([SGRepoURL stringByAppendingString:@"/issues"]);
    }]];
    _report.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;

    UIStackView *note = [[UIStackView alloc] initWithArrangedSubviews:@[line, _report]];
    note.axis = UILayoutConstraintAxisVertical;
    note.alignment = UIStackViewAlignmentLeading;
    note.spacing = 2;
    note.layoutMargins = UIEdgeInsetsMake(4, 4, 0, 4);
    note.layoutMarginsRelativeArrangement = YES;
    return note;
}

- (void)updateNote {
    BOOL untested = _redesigned.selected && !SGRedesignAvailable();
    if (untested) {
        _noteIcon.image = [UIImage systemImageNamed:@"exclamationmark.triangle.fill"];
        _noteIcon.tintColor = UIColor.systemYellowColor;
        _noteText.text = SGRedesignUntestedWarning();
    } else {
        _noteIcon.image = [UIImage systemImageNamed:@"info.circle.fill"];
        _noteIcon.tintColor = SGGrey();
        _noteText.text = @"Apple Music style lyrics, the redesigned player and the glass tab bar come with the redesign only.";
    }
    _report.hidden = !untested || !SGRepoURL;
    _note.hidden = _redesigned.selected && !untested;
    _splitTip.hidden = !_redesigned.selected;
    _lyricsTip.text = [(_redesigned.selected ? @"A live preview of the look, the sources in order, and lyrics even where Spotify has none."
                                             : @"The sources in order, and lyrics even where Spotify has none.")
                       stringByAppendingString:@"\nMod Settings > Lyrics"];
}

- (UIView *)tipsView {
    UIStackView *split = cardRow(@"rectangle.split.2x1", @"Split Tabs",
                                 @"Any tab, Queue for one, on a bar of its own at the trailing end.\nMod Settings > Tab bar > Split Tabs", nil);
    _splitTip = split;
    UIStackView *lyrics = cardRow(@"quote.bubble", @"Lyrics", @"", nil);
    _lyricsTip = (UILabel *)((UIStackView *)lyrics.arrangedSubviews.lastObject).arrangedSubviews.lastObject;
    BOOL liveActivity = NO;
    if (@available(iOS 17.0, *)) liveActivity = YES;
    UIStackView *airPods = cardRow(@"airpods.pro", liveActivity ? @"AirPods gestures, Live Activity" : @"AirPods gestures",
                                   liveActivity ? @"Nod twice or shake your head to control the music, with a chime; and the track on the "
                                                  @"lock screen. Either look.\nMod Settings > AirPods gestures, Live Activity"
                                                : @"Nod twice or shake your head to control the music, with a chime. Either look."
                                                  @"\nMod Settings > AirPods gestures", nil);
    return tipsCard(@[split, lyrics, airPods]);
}

#pragma mark steps

- (SGSetupSong *)topSong {
    return _songs.firstObject;
}

- (NSString *)songLine:(SGSetupSong *)song {
    if (!song) return @"";
    return song.album.length ? [NSString stringWithFormat:@"%@ \u00b7 %@", song.artist, song.album]
                             : song.artist;
}

// A cover view for a song at a size, rounded, filled async with identity checks.
- (UIImageView *)coverView:(SGSetupSong *)song size:(CGFloat)size radius:(CGFloat)radius {
    UIImageView *cover = [UIImageView new];
    cover.contentMode = UIViewContentModeScaleAspectFill;
    cover.clipsToBounds = YES;
    cover.layer.cornerRadius = radius;
    cover.layer.cornerCurve = kCACornerCurveContinuous;
    cover.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
    [cover.widthAnchor constraintEqualToConstant:size].active = YES;
    [cover.heightAnchor constraintEqualToConstant:size].active = YES;
    SGSetupSongCover(song, cover, size);
    return cover;
}

// One of the user's songs as a row: cover, title, artist line.
- (UIStackView *)songRow:(SGSetupSong *)song {
    UILabel *title = setupLabel(song.title, 15, UIFontWeightSemibold, UIColor.whiteColor);
    title.numberOfLines = 1;
    UILabel *artist = setupLabel([self songLine:song], 13, UIFontWeightRegular, SGGrey());
    artist.numberOfLines = 1;
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[title, artist]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[[self coverView:song size:44 radius:8], text]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    return row;
}

- (NSArray<UIView *> *)welcomeStep {
    _logo = [SGTourLogo new];
    _logo.translatesAutoresizingMaskIntoConstraints = NO;
    [_logo.widthAnchor constraintEqualToConstant:88].active = YES;
    [_logo.heightAnchor constraintEqualToConstant:88].active = YES;
    UIStackView *strip = [[UIStackView alloc] initWithArrangedSubviews:@[_logo]];
    strip.alignment = UIStackViewAlignmentCenter;

    UILabel *heading = setupHeading(@"Spotify,\nin glass.");
    heading.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = setupLabel(@"The Redesigned UI, lyrics that sing along, and a setup built around your own songs.",
                              14, UIFontWeightRegular, SGGrey());
    sub.textAlignment = NSTextAlignmentCenter;

    UIView *account = setupCard(@[cardRow(@"person.crop.circle", @"Your account stays yours",
                                          @"Same songs, same plan. Flytify changes the look, not your subscription.", nil)], 0);
    SGSetupSong *top = [self topSong];
    UILabel *planTitle = setupLabel(@"Your plan", 15, UIFontWeightRegular, UIColor.whiteColor);
    [planTitle setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *planPill = setupLabel(@"Flytify", 13, UIFontWeightSemibold, UIColor.blackColor);
    planPill.textAlignment = NSTextAlignmentCenter;
    planPill.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1];
    planPill.layer.cornerRadius = 7;
    planPill.layer.masksToBounds = YES;
    [planPill.widthAnchor constraintEqualToConstant:68].active = YES;
    [planPill.heightAnchor constraintEqualToConstant:24].active = YES;
    UIStackView *planRow = [[UIStackView alloc] initWithArrangedSubviews:@[planTitle, planPill]];
    planRow.alignment = UIStackViewAlignmentCenter;
    UIView *saved = setupCard(@[
        setupSectionTitle(top.sample ? @"YOUR SAVED SONGS \u00b7 EXAMPLE SHOWN" : @"YOUR SAVED SONGS"),
        [self songRow:top],
        planRow,
        setupLabel(@"Same songs, same plan \u2014 only the look changes.", 13, UIFontWeightRegular, SGGrey()),
    ], 12);
    UIView *features = setupCard(@[
        cardRow(@"quote.bubble", @"Lyrics, word by word", @"Each word lights up as it is sung. Tap a line to jump there.", nil),
        cardRow(@"lock.iphone", @"Lyrics on the lock screen", @"The line being sung becomes the artwork, in a look you pick.", nil),
        cardRow(@"chart.bar", @"Listening stats", @"What you played this month, kept on the phone.", nil),
    ], 16);
    return @[strip, setupEyebrow(@"FLYTIFY"), heading, sub, saved, account, features];
}

- (NSArray<UIView *> *)lookStep {
    BOOL glass = SGRedesignAvailable();
    BOOL pickedBefore = _redesigned != nil, wasRedesigned = _redesigned.selected;
    NSString *redesign = glass ? @"Liquid Glass everywhere. New player, lyrics page, tab bar and artist pages."
                               : [NSString stringWithFormat:@"Liquid Glass everywhere. Untested on iOS %@.", UIDevice.currentDevice.systemVersion];
    _redesigned = [[SGLookCard alloc] initWithSymbol:@"sparkles" title:@"Redesigned" subtitle:redesign];
    _legacy = [[SGLookCard alloc] initWithSymbol:@"slider.horizontal.3" title:@"Native" subtitle:@"Spotify's own screens, with Flytify extras on top."];
    for (SGLookCard *card in @[_redesigned, _legacy]) [card addTarget:self action:@selector(picked:) forControlEvents:UIControlEventTouchUpInside];
    BOOL redesigned = pickedBefore ? wasRedesigned
                      : SGFlag(SGKeySetupSeen, NO) ? SGRedesignedUIStored() : glass;
    _redesigned.selected = redesigned;
    _legacy.selected = !redesigned;
    _note = [self noteView];

    BOOL adsWas = _ads ? _ads.on : adFree();
    _ads = [UISwitch new];
    _ads.onTintColor = SGPink();
    _ads.on = adsWas;
    _adsCard = [[SGLookCard alloc] initWithSymbol:@"speaker.slash" title:@"No ads"
                                         subtitle:@"No ads, no Premium upsells, and Premium spoofed." accessory:_ads];
    [_adsCard addTarget:self action:@selector(toggleAds) forControlEvents:UIControlEventTouchUpInside];
    _adsCard.isAccessibilityElement = YES;
    _adsCard.accessibilityLabel = @"No ads";
    _adsCard.accessibilityHint = @"No ads, no Premium upsells, and Premium spoofed.";
    _adsCard.accessibilityValue = _ads.on ? @"On" : @"Off";
    if (@available(iOS 17.0, *)) _adsCard.accessibilityTraits = UIAccessibilityTraitToggleButton;
    else _adsCard.accessibilityTraits = UIAccessibilityTraitButton;
    UILabel *adsText = [UILabel new];
    adsText.text = @"Three switches of Premium, ads & privacy, applied at the restart; off leaves each as it is.";
    UIStackView *adsNote = noteLine(SGSymbolView(@"info.circle.fill", 15, UIImageSymbolWeightSemibold, 22), adsText);
    adsNote.arrangedSubviews.firstObject.tintColor = SGGrey();
    adsNote.layoutMargins = UIEdgeInsetsMake(4, 4, 0, 4);
    adsNote.layoutMarginsRelativeArrangement = YES;

    UILabel *sub = setupLabel(@"Two ways in, both built around your saved and most-played songs. Flip it anytime in Mod Settings.",
                              14, UIFontWeightRegular, SGGrey());
    [self updateNote];
    NSMutableArray<UIView *> *topRows = [NSMutableArray arrayWithObject:
        setupSectionTitle([self topSong].sample ? @"YOUR TOP SONGS \u00b7 EXAMPLE SHOWN" : @"YOUR TOP SONGS")];
    for (NSUInteger i = 0; i < MIN(_songs.count, (NSUInteger)3); i++) [topRows addObject:[self songRow:_songs[i]]];
    UIView *topCard = setupCard(topRows, 12);
    NSMutableArray<UIButton *> *edges = [NSMutableArray array];
    NSArray<NSString *> *edgeNames = @[@"Blur", @"Solid", @"Off"];
    for (NSUInteger i = 0; i < edgeNames.count; i++)
        [edges addObject:[self chip:edgeNames[i] tag:(NSInteger)i action:@selector(topEdgePicked:)]];
    _topEdgeChips = edges;
    [self styleChips:_topEdgeChips selected:SGInt(SGRKeyTopEdge, 0)];
    return @[setupEyebrow(@"STEP 1"), setupHeading(@"Pick your look"), sub, topCard, _redesigned, _legacy, _note,
             setupSectionTitle(@"TOP EDGE \u00b7 UNDER THE STATUS BAR"), [self chipRows:_topEdgeChips],
             _adsCard, adsNote];
}

// The live preview pinned over Make it yours: cover, song, progress and the sung line, all
// following the theme, accent and text style as they are picked.
- (UIView *)previewCard {
    _previewCover = [UIView new];
    _previewCover.layer.cornerRadius = 12;
    _previewCover.layer.cornerCurve = kCACornerCurveContinuous;
    _previewCoverImage = [self coverView:[self topSong] size:56 radius:12];
    _previewCoverImage.translatesAutoresizingMaskIntoConstraints = NO;
    [_previewCover addSubview:_previewCoverImage];
    [NSLayoutConstraint activateConstraints:@[
        [_previewCoverImage.topAnchor constraintEqualToAnchor:_previewCover.topAnchor],
        [_previewCoverImage.bottomAnchor constraintEqualToAnchor:_previewCover.bottomAnchor],
        [_previewCoverImage.leadingAnchor constraintEqualToAnchor:_previewCover.leadingAnchor],
        [_previewCoverImage.trailingAnchor constraintEqualToAnchor:_previewCover.trailingAnchor],
    ]];
    UIImageView *glyph = SGSymbolView(@"play.fill", 13, UIImageSymbolWeightBold, 34);
    glyph.tintColor = UIColor.whiteColor;
    glyph.frame = CGRectMake(1, 0, 34, 34);
    _previewPlay = [UIView new];
    _previewPlay.layer.cornerRadius = 17;
    [_previewPlay addSubview:glyph];
    UILabel *title = setupLabel([self topSong].title ?: @"Your top song", 16, UIFontWeightSemibold, UIColor.whiteColor);
    title.numberOfLines = 1;
    UILabel *artist = setupLabel([self songLine:[self topSong]], 13, UIFontWeightRegular, SGGrey());
    artist.numberOfLines = 1;
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[title, artist]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[_previewCover, text, _previewPlay]];
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 12;
    [_previewCover.widthAnchor constraintEqualToConstant:56].active = YES;
    [_previewCover.heightAnchor constraintEqualToConstant:56].active = YES;
    [_previewPlay.widthAnchor constraintEqualToConstant:34].active = YES;
    [_previewPlay.heightAnchor constraintEqualToConstant:34].active = YES;

    UIView *bar = [UIView new];
    bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    bar.layer.cornerRadius = 2;
    _previewProgress = [UIView new];
    _previewProgress.layer.cornerRadius = 2;
    _previewProgress.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:_previewProgress];
    [bar.heightAnchor constraintEqualToConstant:4].active = YES;
    [NSLayoutConstraint activateConstraints:@[
        [_previewProgress.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [_previewProgress.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [_previewProgress.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [_previewProgress.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.38],
    ]];
    _previewLyric = setupLabel([self topSong].title ?: @"Your top song", 17, UIFontWeightBold, UIColor.whiteColor);
    _previewLyric.textAlignment = NSTextAlignmentCenter;
    return setupCard(@[top, bar, _previewLyric], 14);
}

- (void)refreshPreview {
    UIColor *accent = SGColorRGB(_accent);
    _previewCover.backgroundColor = [accent colorWithAlphaComponent:0.55];
    _previewPlay.backgroundColor = accent;
    _previewProgress.backgroundColor = accent;
    // The sung line in the picked style's color; the gradient itself is the Lyrics page's.
    static const NSInteger styleColors[] = {0xFFFFFF, 0xFF5C8A, 0xC7CCD4, 0x9FD8FF, 0xE8B93E, 0xB18CFF, 0x5B8DEF};
    NSInteger style = SGRLyricsTextStyleNow();
    _previewLyric.textColor = SGColorRGB(styleColors[MAX(0, MIN(style, 6))]);
    [self styleChips:_themeChips selected:_themeIndex];
    [self styleChips:_styleChips selected:style];
    for (UIButton *dot in _accentDots) {
        BOOL on = dot.tag == _accent;
        dot.layer.borderColor = (on ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.2]).CGColor;
        dot.layer.borderWidth = on ? 3 : 1;
        dot.accessibilityTraits = on ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}

- (NSArray<UIView *> *)yoursStep {
    NSMutableArray<UIButton *> *themes = [NSMutableArray array];
    NSArray<NSString *> *names = SGRThemePresetNames();
    for (NSUInteger i = 0; i < names.count; i++)
        [themes addObject:[self chip:names[i] tag:(NSInteger)i action:@selector(themePicked:)]];
    _themeChips = themes;

    static const NSInteger accents[] = {0xFF5C8A, 0x1ED760, 0x8B5CF6, 0x38BDF8, 0xFBBF24, 0xFFFFFF, 0xFB7185, 0x2DD4BF};
    static NSString *const accentNames[] = {@"Pink", @"Green", @"Purple", @"Blue", @"Amber", @"Mono", @"Red", @"Teal"};
    NSMutableArray<UIButton *> *dots = [NSMutableArray array];
    UIStackView *dotRow = [UIStackView new];
    dotRow.spacing = 12;
    dotRow.alignment = UIStackViewAlignmentCenter;
    for (NSUInteger i = 0; i < 8; i++) {
        UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
        dot.tag = accents[i];
        dot.backgroundColor = SGColorRGB(accents[i]);
        dot.layer.cornerRadius = 17;
        dot.accessibilityLabel = [accentNames[i] stringByAppendingString:@" accent"];
        [dot addTarget:self action:@selector(accentPicked:) forControlEvents:UIControlEventTouchUpInside];
        [dot.widthAnchor constraintEqualToConstant:34].active = YES;
        [dot.heightAnchor constraintEqualToConstant:34].active = YES;
        [dots addObject:dot];
        [dotRow addArrangedSubview:dot];
    }
    [dotRow addArrangedSubview:[UIView new]];
    _accentDots = dots;

    NSMutableArray<UIButton *> *styles = [NSMutableArray array];
    NSArray<NSString *> *styleNames = SGRLyricsTextStyleNames();
    for (NSUInteger i = 0; i < styleNames.count; i++)
        [styles addObject:[self chip:styleNames[i] tag:(NSInteger)i action:@selector(stylePicked:)]];
    _styleChips = styles;

    _autoAccent = [UISwitch new];
    _autoAccent.onTintColor = setupPink();
    _autoAccent.on = SGFlag(SGRKeyPlayerFollowsCover, NO);
    [_autoAccent addTarget:self action:@selector(autoAccentChanged) forControlEvents:UIControlEventValueChanged];
    UIView *autoCard = setupCard(@[cardRow(@"eyedropper", @"Automatic accent",
                                           @"Pull the color from the cover.", _autoAccent)], 0);

    NSMutableArray<UIButton *> *backgrounds = [NSMutableArray array];
    NSArray<NSString *> *backgroundNames = @[@"Black", @"Pink / black", @"Ice", @"Cover blur"];
    for (NSUInteger i = 0; i < backgroundNames.count; i++)
        [backgrounds addObject:[self chip:backgroundNames[i] tag:(NSInteger)i action:@selector(backgroundPicked:)]];
    _backgroundChips = backgrounds;
    NSInteger backgroundPick = SGRBackgroundKindNow() == SGRBackgroundCover ? 3
        : SGRBackgroundKindNow() == SGRBackgroundGradient
            ? (SGInt(SGRKeyBackgroundGradient, 0) == 1 ? 2 : 1) : 0;
    [self styleChips:_backgroundChips selected:backgroundPick];

    NSMutableArray<UIButton *> *covers = [NSMutableArray array];
    NSArray<NSString *> *coverNames = @[@"Rounded", @"Square", @"Circle", @"Bordered"];
    for (NSUInteger i = 0; i < coverNames.count; i++)
        [covers addObject:[self chip:coverNames[i] tag:(NSInteger)i action:@selector(coverStylePicked:)]];
    _coverChips = covers;
    NSInteger coverPick = SGRArtworkStyle();
    [self styleChips:_coverChips selected:coverPick >= 0 && coverPick <= 3 ? coverPick : 0];

    NSMutableArray<UIButton *> *fonts = [NSMutableArray array];
    NSArray<NSString *> *fontNames = @[@"Default", @"Minecraft", @"Rounded", @"Mono"];
    static const NSInteger fontValues[] = {SGAppFontSpotify, SGAppFontMinecraft, SGAppFontRounded, SGAppFontMono};
    for (NSUInteger i = 0; i < fontNames.count; i++)
        [fonts addObject:[self chip:fontNames[i] tag:fontValues[i] action:@selector(fontPicked:)]];
    _fontChips = fonts;
    [self styleChips:_fontChips selected:SGAppFontChosen()];

    UILabel *sub = setupLabel(@"The preview follows every pick, live \u2014 on your top song, not a stock track.",
                              14, UIFontWeightRegular, SGGrey());
    NSArray<UIView *> *step = @[setupEyebrow(@"STEP 2"), setupHeading(@"Make it yours"), sub, [self previewCard],
                                setupSectionTitle(@"THEME"), [self chipRows:_themeChips],
                                setupSectionTitle(@"ACCENT COLOR"), dotRow, autoCard,
                                setupSectionTitle(@"BACKGROUND"), [self chipRows:_backgroundChips],
                                setupSectionTitle(@"COVER STYLE"), [self chipRows:_coverChips],
                                setupSectionTitle(@"FONT"), [self chipRows:_fontChips],
                                setupSectionTitle(@"LYRICS TEXT STYLE"), [self chipRows:_styleChips]];
    [self refreshPreview];
    return step;
}

- (void)refreshLockPreview {
    static NSString *const names[] = {@"Classic", @"Vinyl", @"Poster", @"Polaroid", @"Messages"};
    _lockStyle.text = names[MAX(0, MIN(_design, 4))];
    _lockCover.layer.cornerRadius = _design == 1 ? 44 : 12;   // Vinyl is the record's label
    _lockCoverImage.layer.cornerRadius = _design == 1 ? 44 : 12;
    _lockCover.backgroundColor = _design == 3 ? UIColor.whiteColor : [setupPink() colorWithAlphaComponent:0.55];
    _lockLyric.font = [UIFont systemFontOfSize:_design == 2 ? 22 : 16 weight:UIFontWeightBold];
    [self styleChips:_designChips selected:_design];
}

- (NSArray<UIView *> *)lockStep {
    UILabel *time = setupLabel(@"9:41", 34, UIFontWeightBold, UIColor.whiteColor);
    time.textAlignment = NSTextAlignmentCenter;
    _lockCover = [UIView new];
    _lockCover.layer.cornerCurve = kCACornerCurveContinuous;
    _lockCover.clipsToBounds = YES;
    _lockCoverImage = [self coverView:[self topSong] size:88 radius:12];
    _lockCoverImage.translatesAutoresizingMaskIntoConstraints = NO;
    [_lockCover addSubview:_lockCoverImage];
    [NSLayoutConstraint activateConstraints:@[
        [_lockCoverImage.topAnchor constraintEqualToAnchor:_lockCover.topAnchor],
        [_lockCoverImage.bottomAnchor constraintEqualToAnchor:_lockCover.bottomAnchor],
        [_lockCoverImage.leadingAnchor constraintEqualToAnchor:_lockCover.leadingAnchor],
        [_lockCoverImage.trailingAnchor constraintEqualToAnchor:_lockCover.trailingAnchor],
    ]];
    [_lockCover.widthAnchor constraintEqualToConstant:88].active = YES;
    [_lockCover.heightAnchor constraintEqualToConstant:88].active = YES;
    UIStackView *coverStrip = [[UIStackView alloc] initWithArrangedSubviews:@[_lockCover]];
    coverStrip.alignment = UIStackViewAlignmentCenter;
    _lockLyric = setupLabel([self topSong].title ?: @"Your top song", 16, UIFontWeightBold, UIColor.whiteColor);
    _lockLyric.textAlignment = NSTextAlignmentCenter;
    _lockStyle = setupLabel(@"Classic", 12, UIFontWeightSemibold, SGGrey());
    _lockStyle.textAlignment = NSTextAlignmentCenter;
    UIView *lockCard = setupCard(@[time, coverStrip, _lockLyric, _lockStyle], 12);

    NSMutableArray<UIButton *> *designs = [NSMutableArray array];
    NSArray<NSString *> *names = @[@"Classic", @"Vinyl", @"Poster", @"Polaroid", @"Messages"];
    for (NSUInteger i = 0; i < names.count; i++)
        [designs addObject:[self chip:names[i] tag:(NSInteger)i action:@selector(designPicked:)]];
    _designChips = designs;

    _shuffle = [UISwitch new];
    _shuffle.onTintColor = setupPink();
    _shuffle.on = SGFlag(SGRKeyPlayerBackgroundShuffle, NO);
    [_shuffle addTarget:self action:@selector(shuffleChanged) forControlEvents:UIControlEventValueChanged];
    UIView *shuffleCard = setupCard(@[cardRow(@"shuffle", @"New background each song",
                                              @"Still, Colors, Fluid, Animated and Visualizer take turns. Your own pick stays saved underneath.",
                                              _shuffle)], 0);

    NSMutableArray<UIButton *> *bars = [NSMutableArray array];
    NSArray<NSString *> *barNames = @[@"Glass", @"Cover blur", @"Solid black", @"Accent tint", @"Minimal", @"Card"];
    for (NSUInteger i = 0; i < barNames.count; i++)
        [bars addObject:[self chip:barNames[i] tag:(NSInteger)i action:@selector(barStylePicked:)]];
    _barChips = bars;
    [self styleChips:_barChips selected:SGInt(SGRKeyBarStyle, 0)];

    UILabel *sub = setupLabel(@"The bar you see all day, and the cover you see when the phone is locked.",
                              14, UIFontWeightRegular, SGGrey());
    NSMutableArray<UIView *> *step = [NSMutableArray arrayWithObjects:setupEyebrow(@"STEP 3"),
                                      setupHeading(@"Player & lock screen"), sub, lockCard,
                                      setupSectionTitle(@"ARTWORK LOOK"), [self chipRows:_designChips], nil];
    if (@available(iOS 26.0, *)) {
    } else {
        [step addObject:setupLabel(@"Full-screen lock screen artwork needs iOS 26; the look is saved for then.",
                                   13, UIFontWeightRegular, SGGrey())];
    }
    [step addObjectsFromArray:@[setupSectionTitle(@"MINI PLAYER STYLE"), [self chipRows:_barChips],
                                setupSectionTitle(@"PLAYER"), shuffleCard]];
    [self refreshLockPreview];
    return step;
}

- (UIView *)summaryRow:(NSString *)symbol color:(UIColor *)color title:(NSString *)title value:(NSString *)value {
    UIImageView *icon = SGSymbolView(symbol, 15, UIImageSymbolWeightSemibold, 30);
    icon.tintColor = UIColor.whiteColor;
    icon.backgroundColor = color;
    icon.layer.cornerRadius = 8;
    icon.layer.cornerCurve = kCACornerCurveContinuous;
    [icon.widthAnchor constraintEqualToConstant:30].active = YES;
    [icon.heightAnchor constraintEqualToConstant:30].active = YES;
    UILabel *name = setupLabel(title, 15, UIFontWeightRegular, UIColor.whiteColor);
    [name setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *read = setupLabel(value, 15, UIFontWeightRegular, SGGrey());
    read.textAlignment = NSTextAlignmentRight;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, name, read]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    return row;
}

- (NSArray<UIView *> *)doneStep {
    UIImageView *check = SGSymbolView(@"checkmark", 30, UIImageSymbolWeightBold, 76);
    check.tintColor = UIColor.whiteColor;
    check.backgroundColor = setupPink();
    check.layer.cornerRadius = 38;
    [check.widthAnchor constraintEqualToConstant:76].active = YES;
    [check.heightAnchor constraintEqualToConstant:76].active = YES;
    UIStackView *strip = [[UIStackView alloc] initWithArrangedSubviews:@[check]];
    strip.alignment = UIStackViewAlignmentCenter;

    UILabel *heading = setupHeading(@"You're in.");
    heading.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = setupLabel(self.needsRestart ? @"Some picks land after a restart. Restart Spotify once and it all applies."
                                                : @"Everything is set. Hold Home to open settings anytime.",
                              14, UIFontWeightRegular, SGGrey());
    sub.textAlignment = NSTextAlignmentCenter;

    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyThemeName] ?: @"Custom";
    static NSString *const designs[] = {@"Classic", @"Vinyl", @"Poster", @"Polaroid", @"Messages"};
    _summary = [UIStackView new];
    _summary.axis = UILayoutConstraintAxisVertical;
    _summary.spacing = 12;
    [_summary addArrangedSubview:setupSectionTitle(@"LOOK")];
    [_summary addArrangedSubview:setupCard(@[
        [self summaryRow:@"sparkles" color:UIColor.systemIndigoColor title:@"Redesigned UI" value:_redesigned.selected ? @"On" : @"Off"],
        [self summaryRow:@"paintpalette" color:setupPink() title:@"Theme" value:theme],
        [self summaryRow:@"quote.bubble" color:UIColor.systemPurpleColor title:@"Lyrics Text style"
                   value:SGRLyricsTextStyleNames()[(NSUInteger)MAX(0, MIN(SGRLyricsTextStyleNow(), 6))]],
    ], 14)];
    static NSString *const edges[] = {@"Blur", @"Solid", @"Off"};
    static NSString *const coverStyles[] = {@"Rounded", @"Square", @"Circle", @"Bordered", @"Minimal"};
    static NSString *const barStyles[] = {@"Glass", @"Cover blur", @"Solid black", @"Accent tint", @"Minimal", @"Card"};
    NSString *backgroundName = SGRBackgroundKindNow() == SGRBackgroundCover ? @"Cover blur"
        : SGRBackgroundKindNow() == SGRBackgroundGradient
            ? SGRBackgroundGradientNames()[(NSUInteger)MAX(0, MIN(SGInt(SGRKeyBackgroundGradient, 0), 5))]
        : SGRBackgroundKindNow() == SGRBackgroundNone ? @"Black" : @"Custom";
    NSString *fontName = SGAppFontChosen() == SGAppFontMinecraft ? @"Minecraft"
        : SGAppFontChosen() == SGAppFontRounded ? @"Rounded"
        : SGAppFontChosen() == SGAppFontMono ? @"Mono"
        : SGAppFontChosen() == SGAppFontSpotify ? @"Default" : @"Custom";
    [_summary addArrangedSubview:setupSectionTitle(@"SCREENS")];
    [_summary addArrangedSubview:setupCard(@[
        [self summaryRow:@"rectangle.topthird.inset.filled" color:UIColor.systemGrayColor title:@"Top edge"
                   value:edges[MAX(0, MIN(SGInt(SGRKeyTopEdge, 0), 2))]],
        [self summaryRow:@"photo.on.rectangle.angled" color:setupPink() title:@"Background" value:backgroundName],
        [self summaryRow:@"square.on.square" color:UIColor.systemOrangeColor title:@"Cover style"
                   value:coverStyles[MAX(0, MIN(SGRArtworkStyle(), 4))]],
        [self summaryRow:@"textformat" color:UIColor.systemPurpleColor title:@"Font" value:fontName],
        [self summaryRow:@"play.rectangle.fill" color:UIColor.systemTealColor title:@"Mini player style"
                   value:barStyles[MAX(0, MIN(SGInt(SGRKeyBarStyle, 0), 5))]],
        [self summaryRow:@"lock.iphone" color:UIColor.systemBlueColor title:@"Artwork look" value:designs[MAX(0, MIN(_design, 4))]],
        [self summaryRow:@"shuffle" color:UIColor.systemTealColor title:@"New background each song" value:_shuffle.on ? @"On" : @"Off"],
        [self summaryRow:@"speaker.slash" color:UIColor.systemRedColor title:@"No ads" value:_ads.on ? @"On" : @"Off"],
    ], 14)];

    UILabel *tipsHeading = setupLabel(@"Easy to miss", 17, UIFontWeightSemibold, UIColor.whiteColor);
    [self updateNote];
    return @[strip, heading, sub, _summary, tipsHeading, [self tipsView]];
}

#pragma mark flow

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.presentationController.delegate = self;

    _back = [UIButton buttonWithType:UIButtonTypeSystem];
    [_back setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    _back.tintColor = UIColor.whiteColor;
    _back.accessibilityLabel = @"Back";
    [_back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    _skip = [UIButton buttonWithType:UIButtonTypeSystem];
    [_skip setTitle:@"Skip" forState:UIControlStateNormal];
    [_skip setTitleColor:SGGrey() forState:UIControlStateNormal];
    _skip.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _skip.accessibilityLabel = @"Skip setup";
    [_skip addTarget:self action:@selector(skipTapped) forControlEvents:UIControlEventTouchUpInside];

    NSMutableArray<UIView *> *dots = [NSMutableArray array];
    NSMutableArray<NSLayoutConstraint *> *widths = [NSMutableArray array];
    UIStackView *dotRow = [UIStackView new];
    dotRow.spacing = 6;
    dotRow.alignment = UIStackViewAlignmentCenter;
    for (NSInteger i = 0; i < 5; i++) {
        UIView *dot = [UIView new];
        dot.layer.cornerRadius = 3.5;
        [dot.heightAnchor constraintEqualToConstant:7].active = YES;
        NSLayoutConstraint *width = [dot.widthAnchor constraintEqualToConstant:7];
        width.active = YES;
        [widths addObject:width];
        [dots addObject:dot];
        [dotRow addArrangedSubview:dot];
    }
    _dots = dots;
    _dotWidths = widths;
    UIStackView *topBar = [[UIStackView alloc] initWithArrangedSubviews:@[_back, dotRow, _skip]];
    topBar.alignment = UIStackViewAlignmentCenter;
    topBar.distribution = UIStackViewDistributionEqualSpacing;
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:topBar];

    _column = [UIStackView new];
    _column.axis = UILayoutConstraintAxisVertical;
    _column.spacing = 14;
    _column.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_column];
    [self.view addSubview:_scroll];

    _primary = SGOnboardingButton(@"Start listening");
    [_primary addTarget:self action:@selector(primaryTapped) forControlEvents:UIControlEventTouchUpInside];
    _secondary = [UIButton buttonWithType:UIButtonTypeSystem];
    [_secondary setTitle:@"Later" forState:UIControlStateNormal];
    [_secondary setTitleColor:SGGrey() forState:UIControlStateNormal];
    _secondary.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _secondary.translatesAutoresizingMaskIntoConstraints = NO;
    [_secondary addTarget:self action:@selector(laterTapped) forControlEvents:UIControlEventTouchUpInside];
    _footer = setupLabel(@"Hold Home to open settings.", 13, UIFontWeightRegular, SGGrey());
    _footer.textAlignment = NSTextAlignmentCenter;
    _footer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_primary];
    [self.view addSubview:_secondary];
    [self.view addSubview:_footer];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *frame = _scroll.frameLayoutGuide, *content = _scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [topBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kMargin],
        [topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kMargin],
        [topBar.heightAnchor constraintEqualToConstant:36],
        [_scroll.topAnchor constraintEqualToAnchor:topBar.bottomAnchor constant:8],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:_primary.topAnchor constant:-12],
        [_column.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [_column.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-24],
        [_column.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:kMargin],
        [_column.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-kMargin],
        [_column.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2 * kMargin],
        [_primary.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kMargin],
        [_primary.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kMargin],
        [_primary.bottomAnchor constraintEqualToAnchor:_secondary.topAnchor constant:-6],
        [_secondary.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kMargin],
        [_secondary.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kMargin],
        [_secondary.bottomAnchor constraintEqualToAnchor:_footer.topAnchor constant:-4],
        [_footer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kMargin],
        [_footer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kMargin],
        [_footer.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
    ]];
    [self showStep:0 animated:NO];
    [self buildLoading];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_loadingDone) {
        // Loading holds about two seconds at most, tap skips it, and nothing waits on the
        // network: covers already harvested draw at once, the rest crossfade in or not.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self finishLoading]; });
    }
    if (_landed || !_logo) return;
    _landed = YES;
    [_logo prepare];
    [_logo landThen:nil];
}

// The loading screen over step one: the user's covers as a mosaic under a scrim, the
// wordmark, equalizer bars in the accent, a shimmer progress line, tap to skip.
- (void)buildLoading {
    _loading = [UIView new];
    _loading.backgroundColor = UIColor.blackColor;
    _loading.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_loading];
    [NSLayoutConstraint activateConstraints:@[
        [_loading.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_loading.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_loading.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_loading.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    NSArray<UIImage *> *covers = SGSetupMosaicCovers(SGTopController().view, _songs);
    UIStackView *mosaic = [UIStackView new];
    mosaic.axis = UILayoutConstraintAxisVertical;
    mosaic.spacing = 3;
    mosaic.translatesAutoresizingMaskIntoConstraints = NO;
    [_loading addSubview:mosaic];
    [NSLayoutConstraint activateConstraints:@[
        [mosaic.topAnchor constraintEqualToAnchor:_loading.topAnchor],
        [mosaic.leadingAnchor constraintEqualToAnchor:_loading.leadingAnchor],
        [mosaic.trailingAnchor constraintEqualToAnchor:_loading.trailingAnchor],
    ]];
    for (NSUInteger rowIndex = 0; rowIndex < 4; rowIndex++) {
        UIStackView *row = [UIStackView new];
        row.spacing = 3;
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSUInteger column = 0; column < 4; column++) {
            NSUInteger index = rowIndex * 4 + column;
            SGSetupSong *song = _songs.count ? _songs[index % _songs.count] : nil;
            UIImageView *tile = [UIImageView new];
            tile.contentMode = UIViewContentModeScaleAspectFill;
            tile.clipsToBounds = YES;
            tile.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
            [tile.heightAnchor constraintEqualToAnchor:tile.widthAnchor].active = YES;
            if (covers.count) tile.image = covers[index % covers.count];
            else SGSetupSongCover(song, tile, 120);
            tile.alpha = 0;
            [row addArrangedSubview:tile];
            [UIView animateWithDuration:0.6 delay:index * 0.04 options:UIViewAnimationOptionAllowUserInteraction
                             animations:^{ tile.alpha = 1; } completion:nil];
        }
        [mosaic addArrangedSubview:row];
    }
    UIView *scrim = [UIView new];
    scrim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.84];
    scrim.translatesAutoresizingMaskIntoConstraints = NO;
    [_loading addSubview:scrim];
    [NSLayoutConstraint activateConstraints:@[
        [scrim.topAnchor constraintEqualToAnchor:_loading.topAnchor],
        [scrim.bottomAnchor constraintEqualToAnchor:_loading.bottomAnchor],
        [scrim.leadingAnchor constraintEqualToAnchor:_loading.leadingAnchor],
        [scrim.trailingAnchor constraintEqualToAnchor:_loading.trailingAnchor],
    ]];

    SGTourLogo *logo = [SGTourLogo new];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    [logo.widthAnchor constraintEqualToConstant:76].active = YES;
    [logo.heightAnchor constraintEqualToConstant:76].active = YES;
    UILabel *wordmark = setupLabel(@"Flytify", 30, UIFontWeightBold, UIColor.whiteColor);
    wordmark.textAlignment = NSTextAlignmentCenter;
    UILabel *tagline = setupLabel(@"Spotify, in glass.", 14, UIFontWeightRegular, SGGrey());
    tagline.textAlignment = NSTextAlignmentCenter;

    UIStackView *eq = [UIStackView new];
    eq.spacing = 5;
    eq.alignment = UIStackViewAlignmentCenter;
    NSMutableArray<UIView *> *bars = [NSMutableArray array];
    for (NSUInteger i = 0; i < 5; i++) {
        UIView *bar = [UIView new];
        bar.backgroundColor = setupPink();
        bar.layer.cornerRadius = 3;
        [bar.widthAnchor constraintEqualToConstant:6].active = YES;
        [bar.heightAnchor constraintEqualToConstant:26].active = YES;
        [bars addObject:bar];
        [eq addArrangedSubview:bar];
    }
    _eqBars = bars;

    UILabel *loading = setupLabel(@"Loading your saved songs", 16, UIFontWeightSemibold, UIColor.whiteColor);
    loading.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = setupLabel(@"These covers come from your library \u2014 the songs you've saved and played most.",
                              13, UIFontWeightRegular, SGGrey());
    sub.textAlignment = NSTextAlignmentCenter;
    UIView *track = [UIView new];
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    track.layer.cornerRadius = 2;
    track.clipsToBounds = YES;
    [track.heightAnchor constraintEqualToConstant:4].active = YES;
    _loadingBar = [UIView new];
    _loadingBar.backgroundColor = setupPink();
    _loadingBar.layer.cornerRadius = 2;
    _loadingBar.translatesAutoresizingMaskIntoConstraints = NO;
    [track addSubview:_loadingBar];
    [NSLayoutConstraint activateConstraints:@[
        [_loadingBar.topAnchor constraintEqualToAnchor:track.topAnchor],
        [_loadingBar.bottomAnchor constraintEqualToAnchor:track.bottomAnchor],
        [_loadingBar.leadingAnchor constraintEqualToAnchor:track.leadingAnchor],
        [_loadingBar.widthAnchor constraintEqualToConstant:0],
    ]];
    UILabel *skip = setupLabel(@"Tap to skip", 13, UIFontWeightRegular, SGGrey());
    skip.textAlignment = NSTextAlignmentCenter;

    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:
        @[logo, wordmark, tagline, eq, loading, sub, track, skip]];
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentCenter;
    column.spacing = 14;
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [_loading addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [column.centerYAnchor constraintEqualToAnchor:_loading.centerYAnchor],
        [column.leadingAnchor constraintEqualToAnchor:_loading.leadingAnchor constant:32],
        [column.trailingAnchor constraintEqualToAnchor:_loading.trailingAnchor constant:-32],
        [track.widthAnchor constraintEqualToAnchor:column.widthAnchor],
    ]];
    [_loading addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                           action:@selector(finishLoading)]];
    _loading.isAccessibilityElement = YES;
    _loading.accessibilityLabel = @"Loading your saved songs. Tap to skip.";
    _loading.accessibilityTraits = UIAccessibilityTraitButton;

    if (!UIAccessibilityIsReduceMotionEnabled()) {
        for (NSUInteger i = 0; i < _eqBars.count; i++) {
            UIView *bar = _eqBars[i];
            [UIView animateWithDuration:0.45 + i * 0.07 delay:i * 0.09
                                options:UIViewAnimationOptionAutoreverse | UIViewAnimationOptionRepeat |
                                        UIViewAnimationOptionAllowUserInteraction
                             animations:^{ bar.transform = CGAffineTransformMakeScale(1, 0.35); }
                             completion:nil];
        }
    }
    [self.view layoutIfNeeded];
    [UIView animateWithDuration:1.6 delay:0 options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{
                         for (NSLayoutConstraint *constraint in self->_loadingBar.superview.constraints) {
                             if (constraint.firstItem == self->_loadingBar &&
                                 constraint.firstAttribute == NSLayoutAttributeWidth)
                                 constraint.constant = self->_loadingBar.superview.bounds.size.width;
                         }
                         [self->_loading layoutIfNeeded];
                     } completion:nil];
    [logo prepare];
    [logo landThen:nil];
}

- (void)finishLoading {
    if (_loadingDone) return;
    _loadingDone = YES;
    UIView *loading = _loading;
    [UIView animateWithDuration:0.45 animations:^{
        loading.alpha = 0;
        loading.transform = CGAffineTransformMakeScale(1.04, 1.04);
    } completion:^(BOOL finished) {
        [loading removeFromSuperview];
    }];
    _loading = nil;
}

- (NSArray<UIView *> *)stepViews:(NSInteger)step {
    switch (step) {
        case 0: return [self welcomeStep];
        case 1: return [self lookStep];
        case 2: return [self yoursStep];
        case 3: return [self lockStep];
        default: return [self doneStep];
    }
}

- (void)showStep:(NSInteger)step animated:(BOOL)animated {
    _step = step;
    for (UIView *view in _column.arrangedSubviews.copy) {
        [_column removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    NSArray<UIView *> *views = [self stepViews:step];
    for (UIView *view in views) [_column addArrangedSubview:view];
    [_scroll setContentOffset:CGPointMake(0, -_scroll.adjustedContentInset.top) animated:NO];

    for (NSInteger i = 0; i < (NSInteger)_dots.count; i++) {
        UIView *dot = _dots[(NSUInteger)i];
        dot.backgroundColor = i == step ? setupPink() : [UIColor colorWithWhite:1 alpha:0.2];
        _dotWidths[(NSUInteger)i].constant = i == step ? 22 : 7;
    }
    _back.hidden = step == 0;
    _skip.hidden = step == 0 || step == 4;   // Welcome's Skip sits below Start listening instead
    _secondary.hidden = !(step == 0 || (step == 4 && self.needsRestart));
    [_secondary setTitle:step == 0 ? @"Skip" : @"Later" forState:UIControlStateNormal];
    _secondary.accessibilityLabel = step == 0 ? @"Skip setup" : @"Later";
    _footer.hidden = step != 0 && step != 4;
    NSString *title = step == 0 ? @"Start listening"
                    : step < 4 ? @"Continue"
                    : self.needsRestart ? @"Restart now" : @"Start listening";
    UIButtonConfiguration *config = _primary.configuration;
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title
        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]}];
    _primary.configuration = config;
    [self.view layoutIfNeeded];

    if (!animated) return;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    for (NSUInteger i = 0; i < views.count; i++) {
        UIView *view = views[i];
        view.alpha = 0;
        if (!reduce) view.transform = CGAffineTransformMakeTranslation(0, 18);
        UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:0.45 dampingRatio:0.9 animations:^{
            view.alpha = 1;
            view.transform = CGAffineTransformIdentity;
        }];
        [animator startAnimationAfterDelay:i * 0.04];
    }
}

- (BOOL)needsRestart {
    return (_redesigned && _redesigned.selected != SGRedesignedUI())
        || (_ads && _ads.on && !adFree())
        || _lookChanged || _fontChanged || _topEdgeChanged
        || (_shuffle && _shuffle.on != _shuffleWas);
}

// The look and the ad switches are stored when the setup ends or is skipped past their step,
// so a pick made and then skipped still counts, and one never reached changes nothing.
- (void)applyLookPicks {
    if (!_redesigned) return;
    SGSetRedesignedUI(_redesigned.selected);
    if (_ads.on) for (NSString *key in adKeys()) SGSetEnabled(key, YES);
}

- (void)markSeen {
    SGSetEnabled(SGKeyOnboardingSeen, YES);
    SGSetEnabled(SGKeySetupSeen, YES);
}

- (void)dismissSetup {
    [self dismissViewControllerAnimated:YES completion:^{ SGShowSigningFixIfPending(); }];
}

- (void)primaryTapped {
    if (_step < 4) {
        [self showStep:_step + 1 animated:YES];
        return;
    }
    [self applyLookPicks];
    [self markSeen];
    if (self.needsRestart) {
        SGRestartSpotify();
        return;
    }
    [self dismissSetup];
}

- (void)laterTapped {
    if (_step == 0) {   // the secondary button is Welcome's Skip, below Start listening
        [self skipTapped];
        return;
    }
    [self applyLookPicks];
    [self markSeen];
    [self dismissSetup];
}

// Skipping asks first: only the confirmation marks setup seen and dismisses. Picks already
// made stay; nothing else changes, and Mod > Replay setup brings it back.
- (void)skipTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Skip setup?"
        message:@"You can replay it anytime in Mod Settings."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Keep going" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Skip" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self applyLookPicks];
        [self markSeen];
        [self dismissSetup];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)backTapped {
    if (_step > 0) [self showStep:_step - 1 animated:YES];
}

// Swipe-down is a skip: seen, picks kept, nothing else touched.
- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
    [self applyLookPicks];
    [self markSeen];
    SGShowSigningFixIfPending();
}

#pragma mark picks

- (void)picked:(SGLookCard *)card {
    _redesigned.selected = card == _redesigned;
    _legacy.selected = card == _legacy;
    [UIView animateWithDuration:0.25 animations:^{
        [self updateNote];
        self->_note.alpha = self->_note.hidden ? 0 : 1;
        [self.view layoutIfNeeded];
    }];
}

- (void)toggleAds {
    [_ads setOn:!_ads.on animated:YES];
    _adsCard.accessibilityValue = _ads.on ? @"On" : @"Off";
}

- (void)themePicked:(UIButton *)sender {
    _themeIndex = sender.tag;
    SGRApplyThemePreset((NSUInteger)sender.tag);
    _accent = SGRThemePresetAccent((NSUInteger)sender.tag);
    if (_accent < 0) _accent = SGSpotifyGreen;
    _lookChanged = YES;
    [self refreshPreview];
}

- (void)accentPicked:(UIButton *)sender {
    _accent = sender.tag;
    _themeIndex = -1;
    SGRSetAccentRGB(_accent);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyThemeName];
    _lookChanged = YES;
    [self refreshPreview];
}

- (void)stylePicked:(UIButton *)sender {
    SGRSetLyricsTextStyle((SGRLyricsTextStyle)sender.tag);
    [self refreshPreview];
}

- (void)designPicked:(UIButton *)sender {
    _design = sender.tag;
    SGSetInt(SGKeyLockScreenLyricsDesign, _design);
    // Picking a look means the lyrics are the artwork; Classic leaves the artwork choice alone.
    if (_design != 0 && !SGLockArtworkShowsLyrics(SGLockScreenArtwork()))
        SGSetInt(SGKeyLockScreenArtwork, SGLockArtworkLyrics);
    [self refreshLockPreview];
}

- (void)shuffleChanged {
    SGSetEnabled(SGRKeyPlayerBackgroundShuffle, _shuffle.on);
}

- (void)popChip:(UIButton *)chip {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    chip.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.6
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ chip.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)topEdgePicked:(UIButton *)sender {
    SGSetInt(SGRKeyTopEdge, sender.tag);
    SGSetInt(@"spotifyglass.topEdge", sender.tag);   // the native look's copy of the same pick
    _topEdgeChanged = YES;
    [self styleChips:_topEdgeChips selected:sender.tag];
    [self popChip:sender];
}

- (void)autoAccentChanged {
    SGSetEnabled(SGRKeyPlayerFollowsCover, _autoAccent.on);
}

- (void)backgroundPicked:(UIButton *)sender {
    switch (sender.tag) {
        case 1: SGSetInt(SGRKeyBackgroundKind, SGRBackgroundGradient); SGSetInt(SGRKeyBackgroundGradient, 0); break;
        case 2: SGSetInt(SGRKeyBackgroundKind, SGRBackgroundGradient); SGSetInt(SGRKeyBackgroundGradient, 1); break;
        case 3: SGSetInt(SGRKeyBackgroundKind, SGRBackgroundCover); break;
        default: SGSetInt(SGRKeyBackgroundKind, SGRBackgroundNone); break;
    }
    SGRBackgroundChanged();
    [self styleChips:_backgroundChips selected:sender.tag];
    [self popChip:sender];
}

- (void)coverStylePicked:(UIButton *)sender {
    SGSetInt(SGRKeyCoverStyle, sender.tag == 3 ? 3 : sender.tag);
    if (_previewCoverImage) {
        _previewCoverImage.layer.cornerRadius = sender.tag == 1 ? 0 : sender.tag == 2 ? 28 : 12;
        _previewCoverImage.layer.borderWidth = sender.tag == 3 ? 2 : 0;
        _previewCoverImage.layer.borderColor = setupPink().CGColor;
    }
    [self styleChips:_coverChips selected:sender.tag];
    [self popChip:sender];
}

- (void)fontPicked:(UIButton *)sender {
    SGSetInt(SGKeyAppFont, sender.tag);
    _fontChanged = YES;
    [self styleChips:_fontChips selected:sender.tag];
    [self popChip:sender];
}

- (void)barStylePicked:(UIButton *)sender {
    SGSetInt(SGRKeyBarStyle, sender.tag);
    SGRBarStyleChanged();
    [self styleChips:_barChips selected:sender.tag];
    [self popChip:sender];
}

@end


#pragma mark - entry

static __weak SGOnboardingController *sg_tour;
static BOOL sg_tourPending = NO;

BOOL SGOnboardingShowing(void) {
    return sg_tour != nil || SGWhatsNewShowing();
}

// The controller the tour can present from right now, or nil to wait: the app must be active,
// the top controller in a foreground window and settled (not an alert, not mid-transition, not
// on its way in or out), and What's new must not hold the screen.
static UIViewController *sg_onboardingPresenter(void) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return nil;
    if (SGWhatsNewShowing()) return nil;
    UIViewController *top = SGTopController();
    if (!top || [top isKindOfClass:UIAlertController.class]) return nil;
    if (!top.isViewLoaded || !top.view.window) return nil;
    if (top.view.window.windowScene.activationState != UISceneActivationStateForegroundActive) return nil;
    if (top.isBeingPresented || top.isBeingDismissed || top.transitionCoordinator) return nil;
    return top;
}

static void sg_showOnboardingAttempt(NSUInteger attempt) {
    if (sg_tour) {
        sg_tourPending = NO;
        return;
    }
    UIViewController *top = sg_onboardingPresenter();
    if (!top) {
        // Bounded: a screen that never settles (an alert that stays, the app backgrounded)
        // gives up instead of retrying for the whole launch. Setup stays unseen, so it gets
        // its turn again next launch.
        if (attempt >= 20) {
            sg_tourPending = NO;
            SGLog(@"onboarding: no settled presenter after %lu retries, waiting for next launch",
                  (unsigned long)attempt);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ sg_showOnboardingAttempt(attempt + 1); });
        return;
    }
    sg_tourPending = NO;
    SGOnboardingController *tour = [SGOnboardingController new];
    sg_tour = tour;
    SGBreadcrumb(@"onboarding.present");
    @try {
        [top presentViewController:tour animated:YES completion:nil];
    } @catch (NSException *exception) {
        sg_tour = nil;
        SGLog(@"onboarding: presenting threw (%@)", exception.name);
    }
}

void SGShowOnboarding(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGShowOnboarding(); });
        return;
    }
    if (sg_tour || sg_tourPending) return;
    sg_tourPending = YES;
    sg_showOnboardingAttempt(0);
}
