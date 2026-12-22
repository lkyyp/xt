#import "AxsSystemMonitorGradient.h"
#import <QuartzCore/QuartzCore.h>
#include <stdint.h>

@interface AxsSystemMonitorGradientView : UIView
@end

@implementation AxsSystemMonitorGradientView
+ (Class)layerClass { return CAGradientLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self=[super initWithFrame:frame])) return nil;
    self.userInteractionEnabled=NO;
    self.accessibilityElementsHidden=YES;
    CAGradientLayer *gradient=(CAGradientLayer *)self.layer;
    gradient.startPoint=CGPointMake(0.06,0.02);
    gradient.endPoint=CGPointMake(.96,.98);
    gradient.locations=@[@0,@.17,@.34,@.51,@.68,@.85,@1];
    [self axs_systemmonitor_applyGradient];
    return self;
}

- (void)axs_systemmonitor_applyGradient {
    // Coral, apricot, gold, mint, cyan, periwinkle, rose.
    static const uint32_t light[]={0xFFC5C2,0xFFDEBD,0xFFF2C6,0xC6EDE0,0xBDEAF5,0xD5D5FF,0xF5C6ED};
    static const uint32_t dark[]={0x6B2B43,0x683A28,0x60501F,0x245342,0x1D5365,0x303C78,0x592C67};
    const uint32_t *palette=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark?dark:light;
    NSMutableArray *colors=[NSMutableArray arrayWithCapacity:7];
    for (NSUInteger i=0;i<7;i++) {
        uint32_t rgb=palette[i];
        UIColor *color=[UIColor colorWithRed:((rgb>>16)&255)/255.0 green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:.91];
        [colors addObject:(__bridge id)color.CGColor];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    ((CAGradientLayer *)self.layer).colors=colors;
    [CATransaction commit];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!previousTraitCollection || [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection])
        [self axs_systemmonitor_applyGradient];
}
@end

void axs_systemmonitor_installGradient(UIView *card) {
    UIVisualEffectView *material=[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    material.frame=card.bounds;
    material.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    material.userInteractionEnabled=NO;
    [card insertSubview:material atIndex:0];
    AxsSystemMonitorGradientView *gradient=[[AxsSystemMonitorGradientView alloc] initWithFrame:card.bounds];
    gradient.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [card insertSubview:gradient aboveSubview:material];
}
