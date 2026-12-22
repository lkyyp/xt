#import <UIKit/UIKit.h>
#import "AxsSystemMonitorConfig.h"
#import "AxsSystemMonitorCoordinator.h"
#import "AxsSystemMonitorPrivate.h"

// The card belongs to the home controller's view, not to a global UIWindow.
%group AxsSystemMonitorHome
%hook SBHomeScreenViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *controller=(UIViewController *)self;
    if (NSThread.isMainThread) [[AxsSystemMonitorCoordinator axs_systemmonitor_shared] axs_systemmonitor_homeAppeared:controller];
    else dispatch_async(dispatch_get_main_queue(), ^{ [[AxsSystemMonitorCoordinator axs_systemmonitor_shared] axs_systemmonitor_homeAppeared:controller]; });
}
- (void)viewWillDisappear:(BOOL)animated {
    UIViewController *controller=(UIViewController *)self;
    if (NSThread.isMainThread) [[AxsSystemMonitorCoordinator axs_systemmonitor_shared] axs_systemmonitor_homeDisappeared:controller];
    else dispatch_async(dispatch_get_main_queue(), ^{ [[AxsSystemMonitorCoordinator axs_systemmonitor_shared] axs_systemmonitor_homeDisappeared:controller]; });
    %orig;
}
%end
%end

%ctor {
    @autoreleasepool {
        Class home = NSClassFromString(@"SBHomeScreenViewController");
        if (home && [home isSubclassOfClass:UIViewController.class] &&
            [home instancesRespondToSelector:@selector(viewDidAppear:)] &&
            [home instancesRespondToSelector:@selector(viewWillDisappear:)]) {
            [AxsSystemMonitorConfig axs_systemmonitor_shared];
            %init(AxsSystemMonitorHome, SBHomeScreenViewController=home);
        }
    }
}
