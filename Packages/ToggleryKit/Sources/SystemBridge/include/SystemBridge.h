#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Undocumented macOS features. Each one is looked up while running: if Apple removes it, its
/// "supported" function returns NO and the app keeps working without it.

BOOL TGNightShiftSupported(void);
BOOL TGNightShiftIsOn(void);
BOOL TGNightShiftSet(BOOL on);
/// The block is called on an unspecified queue.
void TGNightShiftObserve(void (^NS_SWIFT_SENDABLE block)(void));

BOOL TGTrueToneSupported(void);
/// NO when the current display, an external one for example, does not have True Tone.
BOOL TGTrueToneAvailable(void);
BOOL TGTrueToneIsOn(void);
BOOL TGTrueToneSet(BOOL on);

BOOL TGAppearanceSupported(void);
BOOL TGAppearanceIsDark(void);
void TGAppearanceSetDark(BOOL dark);
/// macOS's own "Auto" appearance, which follows sunrise and sunset.
BOOL TGAppearanceIsAutomatic(void);
void TGAppearanceSetAutomatic(BOOL automatic);

BOOL TGLockScreenSupported(void);
BOOL TGLockScreen(void);

NS_ASSUME_NONNULL_END
