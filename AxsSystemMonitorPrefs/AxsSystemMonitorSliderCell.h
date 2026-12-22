#pragma once

#import <Preferences/PSTableCell.h>
#import <Preferences/PSSpecifier.h>
#include <math.h>

@protocol AxsSystemMonitorSliderCellHandler <NSObject>
- (double)axs_systemmonitor_sliderValueForSpecifier:(PSSpecifier *)specifier;
- (void)axs_systemmonitor_setSliderValue:(double)value specifier:(PSSpecifier *)specifier;
@end

@interface AxsSystemMonitorSliderCell : PSTableCell
@property (nonatomic, weak) id<AxsSystemMonitorSliderCellHandler> handler;
- (void)axs_systemmonitor_reloadState;
@end
