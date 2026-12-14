#import <AppKit/AppKit.h>
BOOL ATInstallTrayItem(NSTouchBarItem *item);
BOOL ATPresentBar(NSTouchBar *bar, NSString *identifier);
void ATDismissBar(NSTouchBar *bar);
void ATRemoveTrayItem(NSTouchBarItem *item);
