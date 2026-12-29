#import "AdBlocker.h"
#import <objc/runtime.h>
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "Core/SGLog.h"

BOOL g_bAdBlockerEnabled = NO;

static NSUInteger g_adBlockerStopped = 0;
static Method g_adBlockerMethods[512];
static IMP g_adBlockerOriginals[512];
static int g_adBlockerHooks = 0;
static BOOL g_adBlockerInitialized = NO;
static BOOL g_adBlockerPresentationGuard = NO;

#pragma mark - hook bookkeeping

static BOOL sgAlreadyHooked(Method method) {
    for (int i = 0; i < g_adBlockerHooks; i++) {
        if (g_adBlockerMethods[i] == method) return YES;
    }
    return NO;
}

static void sgRemember(Method method, IMP original) {
    if (!method || sgAlreadyHooked(method)) return;
    if (g_adBlockerHooks < (int)(sizeof(g_adBlockerMethods) / sizeof(g_adBlockerMethods[0]))) {
        g_adBlockerMethods[g_adBlockerHooks] = method;
        g_adBlockerOriginals[g_adBlockerHooks] = original;
        g_adBlockerHooks++;
    }
}

static BOOL sgRecordHook(Method method, IMP replacement) {
    if (!method || sgAlreadyHooked(method)) return NO;
    IMP original = method_setImplementation(method, replacement);
    sgRemember(method, original);
    return YES;
}

// The Method defined directly on cls for sel, or NULL if cls only inherits it.
static Method sgOwnMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    if (!methods) return NULL;
    Method found = NULL;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == sel) { found = methods[i]; break; }
    }
    free(methods);
    return found;
}

#pragma mark - ad class heuristics

static NSArray<NSString *> *sgTokens(NSString *name) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    unichar previous = 0;
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        BOOL alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
        if (!alpha) {
            if (current.length) {
                [words addObject:current.lowercaseString];
                [current setString:@""];
            }
            previous = c;
            continue;
        }
        BOOL upper = (c >= 'A' && c <= 'Z');
        BOOL prevLowerOrDigit = (previous >= 'a' && previous <= 'z') || (previous >= '0' && previous <= '9');
        if (upper && current.length && prevLowerOrDigit) {
            [words addObject:current.lowercaseString];
            [current setString:@""];
        }
        [current appendFormat:@"%C", c];
        previous = c;
    }
    if (current.length) [words addObject:current.lowercaseString];
    return words;
}

static BOOL sgIsAdWord(NSString *word) {
    static NSSet<NSString *> *exact;
    static NSArray<NSString *> *roots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        exact = [NSSet setWithArray:@[
            @"ad", @"ads", @"advert", @"adverts", @"advertisement", @"advertisements", @"advertising",
            @"advertiser", @"adservice", @"adservices", @"adimpl", @"adsimpl", @"adplatform", @"adsplatform",
            @"adloader", @"adloading", @"adplayer", @"adview", @"adcell", @"adcard", @"adbanner",
            @"bannerad", @"nativead", @"nativeads", @"sponsored", @"sponsor", @"sponsorship", @"promoted",
            @"promotion", @"promotions", @"campaign", @"campaigns", @"billboard", @"interstitial",
            @"preroll", @"midroll", @"postroll", @"leavebehind", @"upsell", @"upsells", @"upsellservice",
            @"upsellimpl", @"paywall", @"adsense", @"adtech", @"adblock", @"adblocker",
        ]];
        roots = @[@"advert", @"sponsor", @"upsell", @"campaign", @"interstitial", @"billboard",
                  @"preroll", @"midroll", @"postroll", @"leavebehind", @"paywall"];
    });
    if ([exact containsObject:word]) return YES;
    for (NSString *root in roots) {
        if ([word containsString:root]) return YES;
    }
    return NO;
}

static BOOL sgClassIsAd(NSString *name) {
    if (!name.length) return NO;
    for (NSString *word in sgTokens(name)) {
        if (sgIsAdWord(word)) return YES;
    }
    return NO;
}

#pragma mark - hooks

static void sgSilenceService(Class cls) {
    if (!cls) return;
    SEL sel = sel_registerName("load");
    Method method = sgOwnMethod(cls, sel);
    if (!method || sgAlreadyHooked(method)) return;
    if (method_getNumberOfArguments(method) != 2) return;
    char return_type[16];
    method_getReturnType(method, return_type, sizeof(return_type));
    if (return_type[0] != 'v') return;
    IMP hook = imp_implementationWithBlock(^(id self) {
        g_adBlockerStopped++;
    });
    sgRecordHook(method, hook);
}

static void sgHideAdView(Class cls) {
    if (!cls || ![cls isSubclassOfClass:UIView.class]) return;
    SEL sel = sel_registerName("didMoveToSuperview");
    Method existing = class_getInstanceMethod(cls, sel);
    if (!existing) return;
    Method own = sgOwnMethod(cls, sel);
    if (own && sgAlreadyHooked(own)) return;
    IMP original = method_getImplementation(existing);
    IMP hook = imp_implementationWithBlock(^(id self) {
        ((void (*)(id, SEL))original)(self, sel);
        if ([self isKindOfClass:UIView.class]) {
            UIView *view = (UIView *)self;
            view.hidden = YES;
            view.userInteractionEnabled = NO;
            if (view.superview) [view removeFromSuperview];
        }
        g_adBlockerStopped++;
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(existing));
    Method installed = sgOwnMethod(cls, sel);
    if (installed) sgRemember(installed, original);
}

static void sgInstallPresentationGuard(void) {
    if (g_adBlockerPresentationGuard) return;
    SEL sel = @selector(presentViewController:animated:completion:);
    Method method = class_getInstanceMethod(UIViewController.class, sel);
    if (!method) return;
    if (sgAlreadyHooked(method)) return;
    void (*original)(id, SEL, UIViewController *, BOOL, void (^)(void)) =
        (void (*)(id, SEL, UIViewController *, BOOL, void (^)(void)))method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id self, UIViewController *target, BOOL animated, void (^completion)(void)) {
        if (target && sgClassIsAd(NSStringFromClass(target.class))) {
            g_adBlockerStopped++;
            if (completion) completion();
            return;
        }
        original(self, sel, target, animated, completion);
    });
    sgRecordHook(method, hook);
    g_adBlockerPresentationGuard = YES;
}

static id sgReadValue(id object, NSString *key) {
    SEL selector = NSSelectorFromString(key);
    if (!object || ![object respondsToSelector:selector]) return nil;
    @try {
        return [object valueForKey:key];
    } @catch (NSException *exception) {
        return nil;
    }
}

static BOOL sgTextSells(NSString *text) {
    if (![text isKindOfClass:NSString.class]) return NO;
    NSString *lower = text.lowercaseString;
    static NSArray<NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @[@"premium", @"upgrade", @"subscribe", @"subscription", @"upsell", @"paywall",
                  @"ad-free", @"ad free", @"free account", @"unlimited skips", @"start premium",
                  @"get premium", @"try free", @"listening without limits", @"free tier"];
    });
    for (NSString *word in words) {
        if ([lower containsString:word]) return YES;
    }
    return NO;
}

static void sgInstallPopupGuard(void) {
    Class cls = NSClassFromString(@"SPTEncorePopUpPresenter");
    if (!cls) return;
    SEL sel = sel_registerName("presentPopUp:");
    Method method = class_getInstanceMethod(cls, sel);
    if (!method || sgAlreadyHooked(method)) return;
    if (method_getNumberOfArguments(method) != 3) return;
    void (*original)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id self, id popUp) {
        id model = sgReadValue(popUp, @"model") ?: popUp;
        NSString *title = sgReadValue(model, @"title");
        if (!title) title = sgReadValue(model, @"dialogTitle");
        NSString *body = sgReadValue(model, @"descriptionText");
        if (!body) body = sgReadValue(model, @"body");
        if (!body) body = sgReadValue(model, @"subtitle");
        if (sgTextSells(title) || sgTextSells(body)) {
            g_adBlockerStopped++;
            return;
        }
        original(self, sel, popUp);
    });
    sgRecordHook(method, hook);
}

#pragma mark - public surface

void AdBlocker_init(void) {
    if (g_adBlockerInitialized) return;
    g_adBlockerInitialized = YES;
    g_bAdBlockerEnabled = YES;

    int count = objc_getClassList(NULL, 0);
    if (count > 0) {
        Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
        if (classes) {
            count = objc_getClassList(classes, count);
            for (int i = 0; i < count; i++) {
                Class cls = classes[i];
                if (!cls) continue;
                NSString *name = NSStringFromClass(cls);
                if (!sgClassIsAd(name)) continue;
                sgSilenceService(cls);
                sgHideAdView(cls);
            }
            free(classes);
        }
    }

    sgInstallPresentationGuard();
    sgInstallPopupGuard();
    SGLog(@"AdBlocker: active (%d hook methods)", g_adBlockerHooks);
}

void AdBlocker_cleanup(void) {
    for (int i = g_adBlockerHooks - 1; i >= 0; i--) {
        method_setImplementation(g_adBlockerMethods[i], g_adBlockerOriginals[i]);
    }
    g_adBlockerHooks = 0;
    g_adBlockerPresentationGuard = NO;
    g_adBlockerInitialized = NO;
    g_bAdBlockerEnabled = NO;
}

NSUInteger AdBlocker_stoppedCount(void) { return g_adBlockerStopped; }
void AdBlocker_resetCounters(void) { g_adBlockerStopped = 0; }

__attribute__((constructor))
static void AdBlocker_auto_init(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id enabled = [defaults objectForKey:@"adBlockerEnabled"];
    if (enabled && ![enabled boolValue]) return;
    AdBlocker_init();
}