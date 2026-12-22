#pragma once
#import <UIKit/UIKit.h>
@interface AxsSystemMonitorCoordinator : NSObject
+ (instancetype)axs_systemmonitor_shared;
- (void)axs_systemmonitor_homeAppeared:(UIViewController *)controller;
- (void)axs_systemmonitor_homeDisappeared:(UIViewController *)controller;
@end
