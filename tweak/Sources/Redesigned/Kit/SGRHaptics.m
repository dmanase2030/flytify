#import "Core/SGCore.h"
#import "SGRHaptics.h"
#import <CoreHaptics/CoreHaptics.h>
#import <QuartzCore/QuartzCore.h>

// Closer than this, two presses are the one touch landing on a row and a control in it.
static const CFTimeInterval kOneTap = 0.05;

void SGRTapHaptic(void) {
    if (!SGEnabled(SGRKeyHaptics)) return;
    static BOOL supported = NO, asked = NO;
    if (!asked) {
        asked = YES;
        supported = CHHapticEngine.capabilitiesForHardware.supportsHaptics;
    }
    if (!supported) return;
    static CFTimeInterval last;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last < kOneTap) return;
    last = now;
    UIImpactFeedbackStyle style = UIImpactFeedbackStyleLight;
    CGFloat intensity = 0.7;
    switch (SGInt(SGRKeyHapticsStrength, 0)) {
        case 1: style = UIImpactFeedbackStyleMedium; intensity = 0.85; break;
        case 2: style = UIImpactFeedbackStyleHeavy; intensity = 1; break;
        default: break;
    }
    // One generator per style, kept: a fresh one each tap starts the Taptic Engine cold.
    static NSMutableDictionary<NSNumber *, UIImpactFeedbackGenerator *> *generators;
    if (!generators) generators = [NSMutableDictionary dictionary];
    UIImpactFeedbackGenerator *generator = generators[@(style)];
    if (!generator) {
        generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
        generators[@(style)] = generator;
    }
    [generator impactOccurredWithIntensity:intensity];
}
