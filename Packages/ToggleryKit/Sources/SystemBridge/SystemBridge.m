#import "SystemBridge.h"
#import <dlfcn.h>

static void *framework(NSString *name) {
    NSString *path = [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", name, name];
    return dlopen(path.fileSystemRepresentation, RTLD_LAZY);
}

#define SYMBOL(type, library, name) ({ \
    static type function; static dispatch_once_t once; \
    dispatch_once(&once, ^{ void *handle = framework(library); if (handle) function = (type)dlsym(handle, name); }); \
    function; })

#pragma mark CoreBrightness

typedef struct { int hour, minute; } TGTime;
typedef struct {
    BOOL active, enabled, sunSchedulePermitted;
    int mode;
    struct { TGTime from, to; } schedule;
    unsigned long long disableFlags;
    BOOL available;
} TGBlueLightStatus;

// The layout of TGBlueLightStatus, as the method itself describes it. Any other one would corrupt memory.
static const char *const kStatusEncoding = "^{?=BBBi{?={?=ii}{?=ii}}QB}";

@protocol TGBlueLightClient
- (BOOL)getBlueLightStatus:(TGBlueLightStatus *)status;
- (BOOL)setEnabled:(BOOL)enabled;
- (void)setStatusNotificationBlock:(void (^)(void))block;
@end

@protocol TGTrueToneClient
- (BOOL)supported;
- (BOOL)available;
- (BOOL)enabled;
- (BOOL)setEnabled:(BOOL)enabled;
@end

static id client(NSString *name, NSArray<NSString *> *selectors) {
    if (!framework(@"CoreBrightness")) return nil;
    Class class = NSClassFromString(name);
    for (NSString *selector in selectors) {
        if (![class instancesRespondToSelector:NSSelectorFromString(selector)]) return nil;
    }
    return [class new];
}

static id<TGBlueLightClient> blueLight(void) {
    static id shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id candidate = client(@"CBBlueLightClient", @[@"getBlueLightStatus:", @"setEnabled:"]);
        NSMethodSignature *signature = [candidate methodSignatureForSelector:@selector(getBlueLightStatus:)];
        if (signature && strcmp([signature getArgumentTypeAtIndex:2], kStatusEncoding) == 0) shared = candidate;
    });
    return shared;
}

static id<TGTrueToneClient> trueTone(void) {
    static id shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = client(@"CBTrueToneClient", @[@"supported", @"available", @"enabled", @"setEnabled:"]);
    });
    return shared;
}

BOOL TGNightShiftSupported(void) {
    TGBlueLightStatus status = {0};
    return [blueLight() getBlueLightStatus:&status] && status.available;
}
BOOL TGNightShiftIsOn(void) {
    TGBlueLightStatus status = {0};
    return [blueLight() getBlueLightStatus:&status] && status.enabled;
}
BOOL TGNightShiftSet(BOOL on) { return [blueLight() setEnabled:on]; }
void TGNightShiftObserve(void (^block)(void)) {
    id<TGBlueLightClient> client = blueLight();
    if ([(id)client respondsToSelector:@selector(setStatusNotificationBlock:)]) [client setStatusNotificationBlock:block];
}

BOOL TGTrueToneSupported(void) { return [trueTone() supported]; }
BOOL TGTrueToneAvailable(void) { return [trueTone() available]; }
BOOL TGTrueToneIsOn(void) { return [trueTone() enabled]; }
BOOL TGTrueToneSet(BOOL on) { return [trueTone() setEnabled:on]; }

#pragma mark SkyLight

typedef BOOL (*Getter)(void);
typedef void (*Setter)(BOOL);

#define GET_DARK SYMBOL(Getter, @"SkyLight", "SLSGetAppearanceThemeLegacy")
#define SET_DARK SYMBOL(Setter, @"SkyLight", "SLSSetAppearanceThemeLegacy")
#define GET_AUTO SYMBOL(Getter, @"SkyLight", "SLSGetAppearanceThemeSwitchesAutomatically")
#define SET_AUTO SYMBOL(Setter, @"SkyLight", "SLSSetAppearanceThemeSwitchesAutomatically")

BOOL TGAppearanceSupported(void) { return GET_DARK && SET_DARK && GET_AUTO && SET_AUTO; }
BOOL TGAppearanceIsDark(void) { return GET_DARK ? GET_DARK() : NO; }
void TGAppearanceSetDark(BOOL dark) { if (SET_DARK) SET_DARK(dark); }
BOOL TGAppearanceIsAutomatic(void) { return GET_AUTO ? GET_AUTO() : NO; }
void TGAppearanceSetAutomatic(BOOL automatic) { if (SET_AUTO) SET_AUTO(automatic); }

#pragma mark login

typedef int (*Lock)(void);
#define LOCK SYMBOL(Lock, @"login", "SACLockScreenImmediate")

BOOL TGLockScreenSupported(void) { return LOCK != NULL; }
BOOL TGLockScreen(void) { return LOCK && LOCK() == 0; }
