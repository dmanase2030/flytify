// The Mod tab page: Marketplace (search + type chips + cards), My Mods (installed, toggles),
// Create (make your own theme, live preview, share code), and a detail page per mod with
// author credit, the original repo link, what installing does on iOS, and whether it needs a
// restart. A restart-needing install/enable/disable offers the same Restart now prompt every
// other restart-requiring setting uses (SGPresentRestartPrompt), once per detail visit.
#import <QuartzCore/QuartzCore.h>
#import "SGMods.h"
#import "Settings/SGPage.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Core/SGPrefs.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/LocalFiles/LocalPlayer.h"

#define SGKeyModsInstalled @"spotifyglass.mods.installed"
#define SGKeyModsEnabled   @"spotifyglass.mods.enabled"
#define SGKeyModsCustom    @"spotifyglass.mods.custom"
#define SGKeyModsSnapshot  @"spotifyglass.mods.snapshot"

#pragma mark - state

static NSMutableArray<NSString *> *sgModIDs(NSString *key) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return [stored isKindOfClass:NSArray.class] ? [stored mutableCopy] : [NSMutableArray array];
}
static void sgSaveIDs(NSString *key, NSArray<NSString *> *ids) {
    [NSUserDefaults.standardUserDefaults setObject:ids forKey:key];
}
static BOOL sgModInstalled(NSString *modID) { return [sgModIDs(SGKeyModsInstalled) containsObject:modID]; }
static BOOL sgModEnabled(NSString *modID) { return [sgModIDs(SGKeyModsEnabled) containsObject:modID]; }

// Mods the user made in Create, stored as dictionaries and shaped like catalog entries.
static NSArray<NSDictionary *> *sgCustomMods(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyModsCustom];
    if (![stored isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *mods = [NSMutableArray array];
    for (NSDictionary *own in stored) {
        if (![own isKindOfClass:NSDictionary.class]) continue;
        NSInteger accent = [own[@"accent"] integerValue];
        NSMutableArray<NSDictionary *> *settings = [NSMutableArray arrayWithArray:@[
            @{@"k": @"spotifyglass.redesign.accent", @"v": @(accent)},
            @{@"k": @"spotifyglass.accent", @"v": @(accent)},
            @{@"k": @"spotifyglass.redesign.theme.background", @"v": @0},
            @{@"k": @"spotifyglass.redesign.cornerRadius", @"v": own[@"radius"] ?: @16},
            @{@"k": @"spotifyglass.redesign.theme.name", @"v": own[@"name"] ?: @"My mod"},
        ]];
        if ([own[@"font"] integerValue] >= 0)
            [settings addObject:@{@"k": @"spotifyglass.font", @"v": own[@"font"]}];
        [mods addObject:@{
            @"id": own[@"id"] ?: @"", @"name": own[@"name"] ?: @"My mod", @"author": @"You",
            @"type": own[@"type"] ?: @"Theme", @"url": @"", @"license": @"Yours",
            @"desc": @"Made in Flytify Create.", @"idea": @"", @"ios": @"Supported",
            @"ios_version": @"iOS version: your accent, corner radius and font, applied through Appearance.",
            @"colors": @[@"#121212", [NSString stringWithFormat:@"#%06lX", (long)accent]],
            @"action": @"theme", @"settings": settings, @"needs_restart": @YES,
            @"note": @"Applies your accent, corner radius and font through Flytify Appearance.",
            @"custom": @YES, @"accent": @(accent), @"radius": own[@"radius"] ?: @16,
            @"font": own[@"font"] ?: @-1,
        }];
    }
    return mods;
}

static NSArray<NSDictionary *> *sgAllMods(void) {
    return [sgCustomMods() arrayByAddingObjectsFromArray:SGModCatalog()];
}

// Applying a mod writes its settings; the values they replace are snapshotted once, so
// disabling or uninstalling puts back exactly what was there before.
static void sgApplyMod(NSDictionary *mod, BOOL on) {
    NSArray<NSDictionary *> *settings = mod[@"settings"];
    if (!settings.count) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *snapshots = [[store objectForKey:SGKeyModsSnapshot] mutableCopy]
        ?: [NSMutableDictionary dictionary];
    NSString *modID = mod[@"id"];
    if (on) {
        if (!snapshots[modID]) {
            NSMutableDictionary *before = [NSMutableDictionary dictionary];
            for (NSDictionary *setting in settings)
                before[setting[@"k"]] = [store objectForKey:setting[@"k"]] ?: NSNull.null;
            snapshots[modID] = before;
            [store setObject:snapshots forKey:SGKeyModsSnapshot];
        }
        for (NSDictionary *setting in settings) [store setObject:setting[@"v"] forKey:setting[@"k"]];
    } else {
        NSDictionary *before = snapshots[modID];
        for (NSDictionary *setting in settings) {
            id old = before[setting[@"k"]];
            if (old && old != NSNull.null) [store setObject:old forKey:setting[@"k"]];
            else [store removeObjectForKey:setting[@"k"]];
        }
    }
}

static void sgInstallMod(NSDictionary *mod) {
    NSMutableArray<NSString *> *installed = sgModIDs(SGKeyModsInstalled);
    if (![installed containsObject:mod[@"id"]]) [installed addObject:mod[@"id"]];
    sgSaveIDs(SGKeyModsInstalled, installed);
    NSMutableArray<NSString *> *enabled = sgModIDs(SGKeyModsEnabled);
    if (![enabled containsObject:mod[@"id"]]) [enabled addObject:mod[@"id"]];
    sgSaveIDs(SGKeyModsEnabled, enabled);
    sgApplyMod(mod, YES);
}
static void sgSetModEnabled(NSDictionary *mod, BOOL on) {
    NSMutableArray<NSString *> *enabled = sgModIDs(SGKeyModsEnabled);
    if (on && ![enabled containsObject:mod[@"id"]]) [enabled addObject:mod[@"id"]];
    if (!on) [enabled removeObject:mod[@"id"]];
    sgSaveIDs(SGKeyModsEnabled, enabled);
    sgApplyMod(mod, on);
}
static void sgUninstallMod(NSDictionary *mod) {
    if (sgModEnabled(mod[@"id"])) sgSetModEnabled(mod, NO);
    NSMutableArray<NSString *> *installed = sgModIDs(SGKeyModsInstalled);
    [installed removeObject:mod[@"id"]];
    sgSaveIDs(SGKeyModsInstalled, installed);
}

#pragma mark - preview

static UIColor *sgHexColor(NSString *hex) {
    unsigned value = 0;
    [[NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]]
        scanHexInt:&value];
    return SGColorRGB((NSInteger)value);
}

// A mini player in the mod's own colors: gradient field, cover square, title lines, progress.
// Drawn from the palette, never a copied screenshot.
static UIView *sgModPreview(NSDictionary *mod, CGFloat height) {
    UIView *preview = [UIView new];
    preview.layer.cornerRadius = 14;
    preview.layer.masksToBounds = YES;
    NSArray<NSString *> *colors = mod[@"colors"];
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[(id)sgHexColor(colors.firstObject ?: @"#121212").CGColor,
                        (id)sgHexColor(colors.count > 1 ? colors[1] : @"#ff5c8a").CGColor];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    [preview.layer addSublayer:gradient];
    preview.tag = 41;   // the gradient, sized in layoutSubviews of the owner

    UIView *cover = [UIView new];
    cover.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    cover.layer.cornerRadius = height > 100 ? 12 : 8;
    UIImageView *note = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"music.note"]];
    note.tintColor = UIColor.whiteColor;
    note.contentMode = UIViewContentModeScaleAspectFit;
    [cover addSubview:note];
    [preview addSubview:cover];
    for (int i = 0; i < 2; i++) {
        UIView *line = [UIView new];
        line.backgroundColor = [UIColor colorWithWhite:1 alpha:i ? 0.45 : 0.9];
        line.layer.cornerRadius = 3;
        [preview addSubview:line];
    }
    UIView *track = [UIView new];
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
    track.layer.cornerRadius = 2;
    UIView *played = [UIView new];
    played.backgroundColor = UIColor.whiteColor;
    played.layer.cornerRadius = 2;
    [track addSubview:played];
    [preview addSubview:track];
    preview.accessibilityLabel = [NSString stringWithFormat:@"%@ preview", mod[@"name"]];
    return preview;
}

static void sgLayoutPreview(UIView *preview) {
    CGRect bounds = preview.bounds;
    for (CALayer *layer in preview.layer.sublayers)
        if ([layer isKindOfClass:CAGradientLayer.class]) layer.frame = bounds;
    NSArray<UIView *> *parts = preview.subviews;
    if (parts.count < 4) return;
    BOOL big = bounds.size.height > 100;
    CGFloat coverSide = big ? 84 : bounds.size.height - 20;
    CGFloat x = big ? 16 : 10;
    parts[0].frame = CGRectMake(x, (bounds.size.height - coverSide) / 2, coverSide, coverSide);
    parts[0].subviews.firstObject.frame = CGRectInset(parts[0].bounds, coverSide * 0.3, coverSide * 0.3);
    CGFloat textX = x + coverSide + 12;
    CGFloat textW = MAX(40, bounds.size.width - textX - 16);
    CGFloat midY = bounds.size.height / 2;
    parts[1].frame = CGRectMake(textX, midY - (big ? 26 : 14), textW * 0.7, big ? 10 : 7);
    parts[2].frame = CGRectMake(textX, midY - (big ? 8 : 2), textW * 0.45, big ? 8 : 6);
    parts[3].frame = CGRectMake(textX, midY + (big ? 14 : 10), textW, 4);
    parts[3].subviews.firstObject.frame = CGRectMake(0, 0, textW * 0.45, 4);
}

static UILabel *sgBadge(NSString *text, UIColor *color) {
    UILabel *badge = [UILabel new];
    badge.text = [NSString stringWithFormat:@"  %@  ", text];
    badge.font = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
    badge.textColor = color;
    badge.backgroundColor = [color colorWithAlphaComponent:0.16];
    badge.layer.cornerRadius = 8;
    badge.layer.masksToBounds = YES;
    badge.textAlignment = NSTextAlignmentCenter;
    return badge;
}

#pragma mark - detail

@interface SGModDetailPage : SGPage
- (instancetype)initWithMod:(NSDictionary *)mod;
@end

@implementation SGModDetailPage {
    NSDictionary *_mod;
    BOOL _restartPrompted;
}

- (instancetype)initWithMod:(NSDictionary *)mod {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _mod = mod;
    self.title = mod[@"name"];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 176)];
    UIView *preview = sgModPreview(_mod, 140);
    preview.frame = CGRectMake(16, 12, 288, 140);
    preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:preview];
    self.tableView.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *preview = self.tableView.tableHeaderView.subviews.firstObject;
    if (preview) {
        preview.frame = CGRectMake(16, 12, self.view.bounds.size.width - 32, 140);
        sgLayoutPreview(preview);
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        NSInteger rows = 1;   // Install, or Enable/Disable
        if (sgModInstalled(_mod[@"id"])) rows += 1;   // Uninstall
        if ([_mod[@"action"] isEqualToString:@"open"]) rows += 1;   // Open
        return rows;
    }
    return 6;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? nil : @"About";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"mod"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:@"mod"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.font = SGTitleFont();
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.font = SGSubtitleFont();
    cell.detailTextLabel.textColor = SGGrey();
    cell.detailTextLabel.numberOfLines = 0;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    BOOL installed = sgModInstalled(_mod[@"id"]);
    BOOL enabled = sgModEnabled(_mod[@"id"]);
    if (indexPath.section == 0) {
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        NSInteger row = indexPath.row;
        if ([_mod[@"action"] isEqualToString:@"open"] && row == [self tableView:tableView
            numberOfRowsInSection:0] - 1) {
            cell.textLabel.text = @"Open";
            cell.detailTextLabel.text = _mod[@"note"];
            cell.textLabel.textColor = SGPink();
        } else if (row == 0) {
            cell.textLabel.text = !installed ? @"Install" : (enabled ? @"Disable" : @"Enable");
            cell.detailTextLabel.text = [_mod[@"needs_restart"] boolValue]
                ? @"Needs a restart to apply. You will be offered Restart now."
                : @"Applies right away, no restart needed.";
            cell.textLabel.textColor = SGPink();
        } else {
            cell.textLabel.text = @"Uninstall";
            cell.detailTextLabel.text = @"Puts back what this mod replaced.";
            cell.textLabel.textColor = SGRed();
        }
        return cell;
    }
    NSArray<NSArray<NSString *> *> *info = @[
        @[@"What it does", _mod[@"desc"] ?: @""],
        @[@"On iOS", _mod[@"ios_version"] ?: @""],
        @[@"Installing", _mod[@"note"] ?: @""],
        @[@"Author", [NSString stringWithFormat:@"%@ · %@", _mod[@"author"] ?: @"",
                       _mod[@"type"] ?: @""]],
        @[@"License", _mod[@"license"] ?: @"unknown"],
        @[@"Original", [_mod[@"url"] length] ? _mod[@"url"] : @"Made in Flytify"],
    ];
    cell.textLabel.text = info[(NSUInteger)indexPath.row][0];
    cell.detailTextLabel.text = info[(NSUInteger)indexPath.row][1];
    if (indexPath.row == 5 && [_mod[@"url"] length]) {
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)offerRestart {
    if (![_mod[@"needs_restart"] boolValue] || _restartPrompted) return;
    _restartPrompted = YES;
    SGPresentRestartPrompt(self, _mod[@"name"]);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        if (indexPath.row == 5 && [_mod[@"url"] length])
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:_mod[@"url"]]
                                             options:@{} completionHandler:nil];
        return;
    }
    NSInteger rows = [self tableView:tableView numberOfRowsInSection:0];
    if ([_mod[@"action"] isEqualToString:@"open"] && indexPath.row == rows - 1) {
        NSString *target = _mod[@"open"];
        if ([target isEqualToString:@"local"]) SGShowPage(self, SGLocalFilesPage());
        else if ([target isEqualToString:@"mods"]) SGShowPage(self, SGModsPage());
        else SGShowPage(self, SGListeningStatsPage());
        return;
    }
    if (indexPath.row == 0) {
        if (!sgModInstalled(_mod[@"id"])) sgInstallMod(_mod);
        else sgSetModEnabled(_mod, !sgModEnabled(_mod[@"id"]));
    } else {
        sgUninstallMod(_mod);
    }
    [tableView reloadData];
    [self offerRestart];
}

@end

#pragma mark - create

@interface SGModCreatePage : SGPage <UITextFieldDelegate>
@end

@implementation SGModCreatePage {
    UITextField *_name;
    NSInteger _accent;
    NSInteger _radius;
    NSInteger _font;
    UIView *_preview;
    BOOL _restartPrompted;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Create a mod";
    _accent = 0xFF5C8A;
    _radius = 16;
    _font = -1;
    return self;
}

- (NSDictionary *)draft {
    return @{@"name": _name.text.length ? _name.text : @"My mod",
             @"colors": @[@"#121212", [NSString stringWithFormat:@"#%06lX", (long)_accent]]};
}

- (void)refreshPreview {
    UIView *fresh = sgModPreview([self draft], 140);
    fresh.frame = _preview.frame;
    fresh.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_preview.superview addSubview:fresh];
    [_preview removeFromSuperview];
    _preview = fresh;
    sgLayoutPreview(_preview);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 176)];
    _preview = sgModPreview([self draft], 140);
    _preview.frame = CGRectMake(16, 12, 288, 140);
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_preview];
    UILabel *note = [[UILabel alloc] initWithFrame:CGRectMake(20, 156, 280, 16)];
    note.text = @"Live preview. Saving needs a restart to apply.";
    note.font = SGSubtitleFont();
    note.textColor = SGGrey();
    note.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:note];
    self.tableView.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _preview.frame = CGRectMake(16, 12, self.view.bounds.size.width - 32, 140);
    sgLayoutPreview(_preview);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 4 : 3;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Your theme" : @"Share";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"create"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                              reuseIdentifier:@"create"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.font = SGTitleFont();
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.font = SGSubtitleFont();
    cell.detailTextLabel.textColor = SGGrey();
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    for (UIView *view in cell.contentView.subviews.copy)
        if (view.tag == 77) [view removeFromSuperview];
    if (indexPath.section == 1) {
        cell.textLabel.text = @[@"Save mod", @"Copy share code", @"Import a share code"]
            [(NSUInteger)indexPath.row];
        cell.detailTextLabel.text = nil;
        cell.textLabel.textColor = SGPink();
        return cell;
    }
    switch (indexPath.row) {
        case 0: {
            cell.textLabel.text = @"Name";
            cell.detailTextLabel.text = nil;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            if (!_name) {
                _name = [UITextField new];
                _name.placeholder = @"My mod";
                _name.textColor = UIColor.whiteColor;
                _name.font = SGTitleFont();
                _name.textAlignment = NSTextAlignmentRight;
                _name.delegate = self;
                _name.returnKeyType = UIReturnKeyDone;
                [_name addTarget:self action:@selector(refreshPreview)
                forControlEvents:UIControlEventEditingChanged];
            }
            _name.tag = 77;
            _name.frame = CGRectMake(cell.contentView.bounds.size.width - 190, 0, 170,
                                     cell.contentView.bounds.size.height);
            _name.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin
                | UIViewAutoresizingFlexibleHeight;
            [cell.contentView addSubview:_name];
            break;
        }
        case 1:
            cell.textLabel.text = @"Accent";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"#%06lX", (long)_accent];
            break;
        case 2:
            cell.textLabel.text = @"Corner radius";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)_radius];
            break;
        default: {
            cell.textLabel.text = @"Font";
            NSArray<NSString *> *fonts = @[@"Keep current", @"Spotify", @"System", @"Rounded",
                                           @"Serif", @"Mono", @"Custom", @"Family", @"Minecraft"];
            cell.detailTextLabel.text = fonts[(NSUInteger)(_font + 1)];
            break;
        }
    }
    return cell;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (NSString *)shareCode {
    NSString *name = _name.text.length ? _name.text : @"My mod";
    return [NSString stringWithFormat:@"flytify-mod:v1:%@:%06lX:%ld:%ld",
            name, (long)_accent, (long)_radius, (long)_font];
}

- (void)saveOwn:(NSDictionary *)own {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSMutableArray *custom = [[store objectForKey:SGKeyModsCustom] mutableCopy]
        ?: [NSMutableArray array];
    [custom removeObjectPassingTest:^BOOL(NSDictionary *mod, NSUInteger idx, BOOL *stop) {
        return [mod[@"id"] isEqualToString:own[@"id"]];
    }];
    [custom insertObject:own atIndex:0];
    [store setObject:custom forKey:SGKeyModsCustom];
    for (NSDictionary *mod in sgCustomMods())
        if ([mod[@"id"] isEqualToString:own[@"id"]]) sgInstallMod(mod);
    if (!_restartPrompted) {
        _restartPrompted = YES;
        SGPresentRestartPrompt(self, own[@"name"]);
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == 1) {
            SGPickColor(@"Accent color", _accent, ^(NSInteger rgb) {
                self->_accent = rgb;
                [self refreshPreview];
                [self.tableView reloadData];
            });
        } else if (indexPath.row == 2) {
            _radius = _radius >= 28 ? 0 : _radius + 4;
            [tableView reloadData];
        } else if (indexPath.row == 3) {
            _font = _font >= 7 ? -1 : _font + 1;
            [tableView reloadData];
        }
        return;
    }
    if (indexPath.row == 0) {
        NSString *name = _name.text.length ? _name.text : @"My mod";
        [self saveOwn:@{@"id": [NSString stringWithFormat:@"custom-%@",
                                 [name.lowercaseString stringByReplacingOccurrencesOfString:@" "
                                                                                 withString:@"-"]],
                        @"name": name, @"type": @"Theme", @"accent": @(_accent),
                        @"radius": @(_radius), @"font": @(_font)}];
    } else if (indexPath.row == 1) {
        UIPasteboard.generalPasteboard.string = [self shareCode];
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"Share code copied"
            message:@"Send it to anyone with Flytify. They paste it under Create, Import a share code."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Done"
                                                  style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"Import a share code" message:nil
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.placeholder = @"flytify-mod:v1:...";
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                                  style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Import"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                NSArray<NSString *> *parts = [alert.textFields.firstObject.text
                    componentsSeparatedByString:@":"];
                if (parts.count < 6 || ![parts[0] isEqualToString:@"flytify-mod"]) return;
                unsigned accent = 0;
                [[NSScanner scannerWithString:parts[3]] scanHexInt:&accent];
                [weakSelf saveOwn:@{
                    @"id": [NSString stringWithFormat:@"custom-%@",
                            [parts[2].lowercaseString stringByReplacingOccurrencesOfString:@" "
                                                                                withString:@"-"]],
                    @"name": parts[2], @"type": @"Theme", @"accent": @(accent),
                    @"radius": @([parts[4] integerValue]), @"font": @([parts[5] integerValue])}];
            }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

@end

#pragma mark - marketplace

@interface SGModsListPage : SGPage <UITextFieldDelegate>
@end

@implementation SGModsListPage {
    NSArray<NSDictionary *> *_mods;
    NSArray<NSDictionary *> *_shown;
    NSString *_type;      // nil = All, @"My Mods" = installed only
    NSString *_query;
    UIScrollView *_chips;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Mods";
    _query = @"";
    return self;
}

- (void)reload {
    _mods = sgAllMods();
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    for (NSDictionary *mod in _mods) {
        if (_type && [_type isEqualToString:@"My Mods"] && !sgModInstalled(mod[@"id"])) continue;
        if (_type && ![_type isEqualToString:@"My Mods"]
            && ![mod[@"type"] isEqualToString:_type]) continue;
        if (_query.length
            && [mod[@"name"] rangeOfString:_query
                                   options:NSCaseInsensitiveSearch].location == NSNotFound
            && [mod[@"author"] rangeOfString:_query
                                     options:NSCaseInsensitiveSearch].location == NSNotFound)
            continue;
        [shown addObject:mod];
    }
    _shown = shown;
    [self buildChips];
    [self.tableView reloadData];
}

- (void)buildChips {
    for (UIView *view in _chips.subviews.copy) [view removeFromSuperview];
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSDictionary *mod in _mods) {
        counts[mod[@"type"]] = @(counts[mod[@"type"]].integerValue + 1);
        if (sgModInstalled(mod[@"id"]))
            counts[@"My Mods"] = @(counts[@"My Mods"].integerValue + 1);
    }
    NSArray<NSString *> *names = @[@"All", @"Theme", @"Extension", @"Snippet", @"Custom App",
                                   @"My Mods", @"Create"];
    CGFloat x = 16;
    for (NSString *name in names) {
        NSString *label = name;
        if ([name isEqualToString:@"All"]) label = [NSString stringWithFormat:@"All %lu",
                                                    (unsigned long)_mods.count];
        else if (![name isEqualToString:@"Create"])
            label = [NSString stringWithFormat:@"%@s %ld",
                     [name isEqualToString:@"My Mods"] ? @"My Mod" : name,
                     (long)counts[name].integerValue];
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:label forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        BOOL selected = ([name isEqualToString:@"All"] && !_type)
            || [name isEqualToString:_type ?: @""];
        [chip setTitleColor:selected ? UIColor.blackColor : UIColor.whiteColor
                   forState:UIControlStateNormal];
        chip.backgroundColor = selected ? SGPink() : SGCard2Background();
        chip.layer.cornerRadius = 16;
        chip.accessibilityLabel = name;
        [chip addTarget:self action:@selector(chipTapped:)
       forControlEvents:UIControlEventTouchUpInside];
        CGSize size = [label sizeWithAttributes:@{NSFontAttributeName: chip.titleLabel.font}];
        chip.frame = CGRectMake(x, 0, size.width + 28, 32);
        [_chips addSubview:chip];
        x += size.width + 36;
    }
    _chips.contentSize = CGSizeMake(x + 8, 32);
}

- (void)chipTapped:(UIButton *)chip {
    NSString *name = chip.accessibilityLabel;
    if ([name isEqualToString:@"Create"]) {
        SGShowPage(self, [SGModCreatePage new]);
        return;
    }
    _type = [name isEqualToString:@"All"] ? nil : name;
    [self reload];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 100)];
    UITextField *search = [[UITextField alloc] initWithFrame:CGRectMake(16, 10, 288, 38)];
    search.placeholder = @"Search mods";
    search.textColor = UIColor.whiteColor;
    search.font = SGTitleFont();
    search.backgroundColor = SGCard2Background();
    search.layer.cornerRadius = 12;
    search.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 1)];
    search.leftViewMode = UITextFieldViewModeAlways;
    search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    search.delegate = self;
    search.returnKeyType = UIReturnKeySearch;
    [search addTarget:self action:@selector(searchChanged:)
     forControlEvents:UIControlEventEditingChanged];
    [header addSubview:search];
    _chips = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 58, 320, 32)];
    _chips.showsHorizontalScrollIndicator = NO;
    _chips.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_chips];
    self.tableView.tableHeaderView = header;
}

- (void)searchChanged:(UITextField *)field {
    _query = field.text ?: @"";
    [self reload];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX(1, (NSInteger)_shown.count);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _type && [_type isEqualToString:@"My Mods"] ? @"Installed" : @"Marketplace";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 76;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"card"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                              reuseIdentifier:@"card"];
    cell.backgroundColor = SGCardBackground();
    for (UIView *view in cell.contentView.subviews.copy) [view removeFromSuperview];
    if (!_shown.count) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectInset(cell.contentView.bounds, 16, 8)];
        empty.text = _type && [_type isEqualToString:@"My Mods"]
            ? @"Nothing installed yet. Install a mod from the marketplace."
            : @"No mods match that search.";
        empty.font = SGSubtitleFont();
        empty.textColor = SGGrey();
        empty.numberOfLines = 0;
        empty.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:empty];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    NSDictionary *mod = _shown[(NSUInteger)indexPath.row];
    CGFloat width = cell.contentView.bounds.size.width;
    UIView *preview = sgModPreview(mod, 56);
    preview.frame = CGRectMake(12, 10, 76, 56);
    [cell.contentView addSubview:preview];
    sgLayoutPreview(preview);

    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(100, 12, width - 190, 20)];
    name.text = mod[@"name"];
    name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    name.textColor = UIColor.whiteColor;
    name.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [cell.contentView addSubview:name];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(100, 34, width - 116, 30)];
    sub.text = [NSString stringWithFormat:@"%@ · %@\n%@", mod[@"author"], mod[@"type"],
                mod[@"desc"] ?: @""];
    sub.font = SGSubtitleFont();
    sub.textColor = SGGrey();
    sub.numberOfLines = 2;
    sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [cell.contentView addSubview:sub];

    BOOL installed = sgModInstalled(mod[@"id"]);
    BOOL adapted = [mod[@"ios"] containsString:@"adapted"];
    UILabel *badge = sgBadge(installed ? (sgModEnabled(mod[@"id"]) ? @"Installed" : @"Off")
                                       : (adapted ? @"iOS Adapted" : @"iOS"),
                             installed ? SGPink() : UIColor.systemGreenColor);
    CGSize badgeSize = [badge.text sizeWithAttributes:@{NSFontAttributeName: badge.font}];
    badge.frame = CGRectMake(width - badgeSize.width - 28, 12, badgeSize.width + 8, 16);
    badge.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [cell.contentView addSubview:badge];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!_shown.count) return;
    SGShowPage(self, [[SGModDetailPage alloc]
        initWithMod:_shown[(NSUInteger)indexPath.row]]);
}

@end

UIViewController *SGModsPage(void) {
    return [SGModsListPage new];
}
