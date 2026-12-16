// Tap feedback for the redesign's own controls (Appearance > Haptics): a tap when a Kit button, a
// redesigned row or card, or a tab of the glass bar is pressed. Playback's own taps stay with
// Vibrations > Controls (Shared/Haptics), under either look; this is the redesign's layer over
// the presses that had none, and it is read on every tap, so it applies at once. On, at Light,
// until switched off -- Controls already taps by default, so a silent redesign would read as the
// odd one out. UIKit's generators keep the system's own haptics setting: with System Haptics off
// in Settings they play nothing, and hardware without a Taptic Engine is left alone too.
// Threading: main thread only.
#import <UIKit/UIKit.h>

#define SGRKeyHaptics @"spotifyglass.redesign.haptics"            // on until switched off
#define SGRKeyHapticsStrength @"spotifyglass.redesign.haptics.strength"   // 0 Light, 1 Medium, 2 Strong

// One tap at the stored strength, while Haptics is on. Presses closer together than a finger
// lifts and lands again are one tap, so a row and the button in it never tap twice.
void SGRTapHaptic(void);
