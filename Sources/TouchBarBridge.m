#import "TouchBarBridge.h"
#import <dlfcn.h>

// Undocumented macOS interfaces, also used by the MIT-licensed MTMR project.
// Loaded at runtime so unsupported OS versions fail without crashing at startup.
@interface NSTouchBarItem (AgentTouchBarPrivate)
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
+ (void)removeSystemTrayItem:(NSTouchBarItem *)item;
@end
@interface NSTouchBar (AgentTouchBarPrivate)
+ (void)presentSystemModalTouchBar:(NSTouchBar *)bar systemTrayItemIdentifier:(NSString *)identifier;
+ (void)dismissSystemModalTouchBar:(NSTouchBar *)bar;
@end

typedef void (*PresenceFunction)(NSString *, BOOL);
static PresenceFunction presence(void) {
    static void *handle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY);
    });
    return handle ? (PresenceFunction)dlsym(handle, "DFRElementSetControlStripPresenceForIdentifier") : NULL;
}
BOOL ATInstallTrayItem(NSTouchBarItem *item) {
    PresenceFunction f = presence();
    if (!f || ![NSTouchBarItem respondsToSelector:@selector(addSystemTrayItem:)]) return NO;
    [NSTouchBarItem addSystemTrayItem:item];
    f(item.identifier, YES);
    return YES;
}
BOOL ATPresentBar(NSTouchBar *bar, NSString *identifier) {
    if (![NSTouchBar respondsToSelector:@selector(presentSystemModalTouchBar:systemTrayItemIdentifier:)]) return NO;
    [NSTouchBar presentSystemModalTouchBar:bar systemTrayItemIdentifier:identifier];
    return YES;
}
void ATDismissBar(NSTouchBar *bar) {
    if ([NSTouchBar respondsToSelector:@selector(dismissSystemModalTouchBar:)]) [NSTouchBar dismissSystemModalTouchBar:bar];
}
void ATRemoveTrayItem(NSTouchBarItem *item) {
    PresenceFunction f = presence();
    if (f) f(item.identifier, NO);
    if ([NSTouchBarItem respondsToSelector:@selector(removeSystemTrayItem:)]) [NSTouchBarItem removeSystemTrayItem:item];
}
