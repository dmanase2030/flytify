#import "SGGlass.h"
#import "SGRuntime.h"

// +effectWithStyle: is the only initializer UIGlassEffect has; a bare -init leaves the material
// unresolved and the pane renders as a plain blur, while the capsule shape, which is the view's
// own property, still comes out right. Spotify's own Reprise glass builds its effect the same way.
// Glass blur strength (Appearance, Redesigned/Kit/SGRTokens.h owns the key; read by key here so
// Core depends on no layer): 0 Light, 1 Medium as shipped, 2 Strong. On iOS 26 the glass takes a
// dark tint of that strength where the effect offers one; before it, the blur material thickens.
static NSInteger glassBlurStrength(void) {
    NSInteger value = [NSUserDefaults.standardUserDefaults integerForKey:@"spotifyglass.redesign.glassBlur"];
    if (![NSUserDefaults.standardUserDefaults objectForKey:@"spotifyglass.redesign.glassBlur"]) value = 1;
    return MIN(2, MAX(0, value));
}

UIVisualEffect *SGGlassEffect(void) {
    NSInteger strength = glassBlurStrength();
    Class glass = NSClassFromString(@"UIGlassEffect");
    if ([glass respondsToSelector:@selector(effectWithStyle:)]) {
        UIVisualEffect *effect = [glass effectWithStyle:0];
        if ([effect respondsToSelector:@selector(setTintColor:)]) {
            CGFloat alpha = strength == 0 ? 0 : strength == 2 ? 0.22 : 0.08;
            [(id)effect setTintColor:[UIColor colorWithWhite:0 alpha:alpha]];
        }
        return effect;
    }
    UIBlurEffectStyle style = strength == 0 ? UIBlurEffectStyleSystemUltraThinMaterialDark
        : strength == 2 ? UIBlurEffectStyleSystemThickMaterialDark
                        : UIBlurEffectStyleSystemChromeMaterialDark;
    return [UIBlurEffect effectWithStyle:style];
}

static UIVisualEffectView *newPane(void) {
    UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    glass.userInteractionEnabled = NO;
    // A pane goes in at index 0, but a host that rebuilds its content puts that in at index 0 too
    // and the pane would end up over it. Depth keeps a pane behind whatever the host draws.
    glass.layer.zPosition = -1;
    return glass;
}

UIVisualEffectView *SGGlassFor(UIView *host, const void *key) {
    UIVisualEffectView *glass = objc_getAssociatedObject(host, key);
    if (!glass) {
        glass = newPane();
        objc_setAssociatedObject(host, key, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.superview != host) [host insertSubview:glass atIndex:0];
    return glass;
}

static char kPanesKey;

UIVisualEffectView *SGGlassAt(UIView *host, NSUInteger index) {
    NSMutableArray<UIVisualEffectView *> *panes = objc_getAssociatedObject(host, &kPanesKey);
    if (!panes) {
        panes = [NSMutableArray array];
        objc_setAssociatedObject(host, &kPanesKey, panes, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (panes.count <= index) [panes addObject:newPane()];
    UIVisualEffectView *glass = panes[index];
    glass.hidden = NO;
    if (glass.superview != host) [host insertSubview:glass atIndex:0];
    return glass;
}

void SGHideGlassFrom(UIView *host, NSUInteger count) {
    NSArray<UIVisualEffectView *> *panes = objc_getAssociatedObject(host, &kPanesKey);
    for (NSUInteger i = count; i < panes.count; i++) panes[i].hidden = YES;
}

void SGShapeGlass(UIView *glass, CGFloat radius, BOOL capsule) {
    Class config = NSClassFromString(@"UICornerConfiguration");
    Class cornerRadius = NSClassFromString(@"UICornerRadius");
    id shape = nil;
    if (config && [glass respondsToSelector:@selector(setCornerConfiguration:)]) {
        if (capsule && [config respondsToSelector:@selector(capsuleConfiguration)]) {
            shape = [config capsuleConfiguration];
        } else if ([config respondsToSelector:@selector(configurationWithUniformRadius:)] && [cornerRadius respondsToSelector:@selector(fixedRadius:)]) {
            shape = [config configurationWithUniformRadius:[cornerRadius fixedRadius:radius]];
        }
    }
    if (shape) {
        [glass setCornerConfiguration:shape];
        glass.clipsToBounds = NO;
    } else {
        glass.layer.cornerRadius = capsule ? glass.bounds.size.height / 2 : radius;
        glass.layer.cornerCurve = kCACornerCurveContinuous;
        glass.clipsToBounds = YES;
    }
}

void SGPresentDark(UIViewController *controller) {
    controller.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    controller.presentationController.overrideTraitCollection = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
}
