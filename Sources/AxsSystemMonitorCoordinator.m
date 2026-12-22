#import "AxsSystemMonitorCoordinator.h"
#import "AxsSystemMonitorConfig.h"
#import "AxsSystemMonitorPreferences.h"
#import "AxsSystemMonitorStats.h"
#import "AxsSystemMonitorCard.h"
#import <math.h>


static double axs_systemmonitor_setting(NSString *key,double fallback,double min,double max) {
    id value=[[AxsSystemMonitorConfig axs_systemmonitor_shared] axs_systemmonitor_valueForKey:key defaultValue:@(fallback)];
    if (![value isKindOfClass:NSNumber.class] || !isfinite([value doubleValue])) return fallback;
    return MAX(min,MIN(max,[value doubleValue]));
}
@interface AxsSystemMonitorCoordinator () <UIGestureRecognizerDelegate>
@property(nonatomic,strong) NSTimer *axs_systemmonitor_liveTimer;
@property(nonatomic,copy) NSArray<UIGestureRecognizer *> *axs_systemmonitor_homeSwipes;
@property(nonatomic,weak) UIView *axs_systemmonitor_swipeHost;
@property(nonatomic) NSTimeInterval axs_systemmonitor_lastToggle;
@property(nonatomic,strong) NSTimer *axs_systemmonitor_dismissTimer;
@property(nonatomic) BOOL axs_systemmonitor_visible;
@property(nonatomic) NSUInteger axs_systemmonitor_visibilityToken;
@property(nonatomic,weak) UIViewController *axs_systemmonitor_home;
@property(nonatomic,strong) AxsSystemMonitorOverlay *axs_systemmonitor_overlay;
@property(nonatomic,strong) dispatch_queue_t axs_systemmonitor_queue;
@property(nonatomic,strong) dispatch_source_t axs_systemmonitor_timer;
@property(nonatomic,strong) AxsSystemMonitorStats *axs_systemmonitor_stats;
@property(nonatomic) BOOL axs_systemmonitor_applicationActive;
@property(nonatomic) BOOL axs_systemmonitor_batteryPreviouslyEnabled;
@property(nonatomic) double axs_systemmonitor_configScale;
@property(nonatomic,copy) NSDictionary *axs_systemmonitor_latest;
@property(nonatomic) NSUInteger axs_systemmonitor_generation;
@end
@implementation AxsSystemMonitorCoordinator
+ (instancetype)axs_systemmonitor_shared {
    static AxsSystemMonitorCoordinator *c; static dispatch_once_t once;
    dispatch_once(&once,^{ c=[self new]; }); return c;
}
- (instancetype)init {
    if ((self=[super init])) {
        _axs_systemmonitor_queue=dispatch_queue_create("com.axs.systemmonitor.stats",DISPATCH_QUEUE_SERIAL);
        _axs_systemmonitor_applicationActive=UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
        NSNotificationCenter *n=NSNotificationCenter.defaultCenter;
        [n addObserver:self selector:@selector(axs_systemmonitor_configChanged:) name:AxsSystemMonitorPreferencesChanged object:nil];
        [n addObserver:self selector:@selector(axs_systemmonitor_active:) name:UIApplicationDidBecomeActiveNotification object:nil];
        [n addObserver:self selector:@selector(axs_systemmonitor_inactive:) name:UIApplicationWillResignActiveNotification object:nil];
        [n addObserver:self selector:@selector(axs_systemmonitor_inactive:) name:UIApplicationDidEnterBackgroundNotification object:nil];

    } return self;
}
- (void)axs_systemmonitor_homeAppeared:(UIViewController *)controller {
    self.axs_systemmonitor_home=controller;
    self.axs_systemmonitor_applicationActive=YES;
    [self axs_systemmonitor_refresh];
}
- (void)axs_systemmonitor_homeDisappeared:(UIViewController *)controller {
    if (controller!=self.axs_systemmonitor_home) return;
    self.axs_systemmonitor_home=nil; [self axs_systemmonitor_refresh];
}
- (void)axs_systemmonitor_active:(NSNotification *)n { self.axs_systemmonitor_applicationActive=YES; [self axs_systemmonitor_refresh]; }
- (void)axs_systemmonitor_inactive:(NSNotification *)n { self.axs_systemmonitor_applicationActive=NO; [self axs_systemmonitor_refresh]; }
- (void)axs_systemmonitor_configChanged:(NSNotification *)n { [self axs_systemmonitor_refresh]; }
- (void)axs_systemmonitor_render {
    if (self.axs_systemmonitor_visible && self.axs_systemmonitor_overlay && self.axs_systemmonitor_latest) {
        [self.axs_systemmonitor_overlay.axs_systemmonitor_card axs_systemmonitor_update:self.axs_systemmonitor_latest battery:UIDevice.currentDevice.batteryLevel dailyQuota:axs_systemmonitor_setting(@"dailyQuota",5,0,100) cycleQuota:axs_systemmonitor_setting(@"cycleQuota",100,0,1000)];
    }
}
- (void)axs_systemmonitor_start {
    if (self.axs_systemmonitor_timer) return;
    dispatch_source_t timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,self.axs_systemmonitor_queue);
    if (!timer) return;
    self.axs_systemmonitor_batteryPreviouslyEnabled=UIDevice.currentDevice.batteryMonitoringEnabled;
    UIDevice.currentDevice.batteryMonitoringEnabled=YES;
    self.axs_systemmonitor_timer=timer;
    NSUInteger generation=++self.axs_systemmonitor_generation;
    __weak typeof(self) weakSelf=self;
    dispatch_source_set_timer(timer,DISPATCH_TIME_NOW,30*NSEC_PER_SEC,2*NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer,^{
        AxsSystemMonitorCoordinator *strongSelf=weakSelf; if (!strongSelf) return;
        if (!strongSelf.axs_systemmonitor_stats) strongSelf.axs_systemmonitor_stats=[AxsSystemMonitorStats new];
        NSDictionary *snapshot=[strongSelf.axs_systemmonitor_stats axs_systemmonitor_sample];
        dispatch_async(dispatch_get_main_queue(),^{
            if (strongSelf.axs_systemmonitor_generation!=generation) return;
            strongSelf.axs_systemmonitor_latest=snapshot; [strongSelf axs_systemmonitor_render];
        });
    });
    dispatch_resume(timer);
}
- (void)axs_systemmonitor_stop {
    if (!self.axs_systemmonitor_timer) return;
    ++self.axs_systemmonitor_generation;
    dispatch_source_cancel(self.axs_systemmonitor_timer); self.axs_systemmonitor_timer=nil;
    UIDevice.currentDevice.batteryMonitoringEnabled=self.axs_systemmonitor_batteryPreviouslyEnabled;
    dispatch_async(self.axs_systemmonitor_queue,^{ [self.axs_systemmonitor_stats axs_systemmonitor_resetBaseline]; });
}
- (void)axs_systemmonitor_refresh {
    BOOL enabled=[[AxsSystemMonitorConfig axs_systemmonitor_shared] axs_systemmonitor_isEnabled];
    UIWindow *window=[self axs_systemmonitor_homeWindow];
    [self axs_systemmonitor_attachHomeSwipe:(enabled && window)?self.axs_systemmonitor_home.view:nil];
    if (!enabled || !window) [self axs_systemmonitor_hide:NO];
    [self axs_systemmonitor_manageSampling:enabled];
    if (self.axs_systemmonitor_visible) {
        double scale=axs_systemmonitor_setting(@"scale",.9,.55,1.35);
        if (scale!=self.axs_systemmonitor_configScale) {
            self.axs_systemmonitor_configScale=scale;
            self.axs_systemmonitor_overlay.axs_systemmonitor_scale=scale;
        }
        if (self.axs_systemmonitor_visible) self.axs_systemmonitor_overlay.alpha=axs_systemmonitor_setting(@"opacity",1,.55,1);
        [self axs_systemmonitor_render];
    }
}
- (UIWindow *)axs_systemmonitor_homeWindow {
    UIViewController *home=self.axs_systemmonitor_home;
    if (!self.axs_systemmonitor_applicationActive || !home.isViewLoaded || home.presentedViewController) return nil;
    UIWindow *window=home.view.window;
    if (!window || window.hidden || window.alpha<.01) return nil;
    // SpringBoard does not necessarily use normal application scene activation.
    // The home controller's appearance and window membership are the primary gate.
    return window;
}
- (void)axs_systemmonitor_attachHomeSwipe:(UIView *)host {
    if (self.axs_systemmonitor_swipeHost==host && (!host || self.axs_systemmonitor_homeSwipes.count==2)) return;
    for (UISwipeGestureRecognizer *g in self.axs_systemmonitor_homeSwipes) [g.view removeGestureRecognizer:g];
    self.axs_systemmonitor_homeSwipes=nil;
    self.axs_systemmonitor_swipeHost=host;
    if (!host) return;
    NSMutableArray *swipes=[NSMutableArray arrayWithCapacity:2];
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionUp),@(UISwipeGestureRecognizerDirectionDown)]) {
        UISwipeGestureRecognizer *gesture=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(axs_systemmonitor_homeSwiped:)];
        gesture.direction=direction.unsignedIntegerValue;
        gesture.numberOfTouchesRequired=1;
        gesture.cancelsTouchesInView=NO;
        gesture.delaysTouchesBegan=NO;
        gesture.delaysTouchesEnded=NO;
        gesture.delegate=self;
        [host addGestureRecognizer:gesture];
        [swipes addObject:gesture];
    }
    self.axs_systemmonitor_homeSwipes=swipes;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (![self.axs_systemmonitor_homeSwipes containsObject:gesture] || ![self axs_systemmonitor_homeWindow]) return NO;
    UIView *host=self.axs_systemmonitor_home.view;
    if (gesture.view!=host || !touch.view) return NO;
    // Keep the panel's own drag / pinch / page gestures independent.
    UIView *overlay=self.axs_systemmonitor_overlay;
    if (overlay.superview && (touch.view==overlay || [touch.view isDescendantOfView:overlay])) return NO;
    CGRect content=UIEdgeInsetsInsetRect(host.bounds,host.safeAreaInsets);
    if (CGRectGetWidth(content)<100 || CGRectGetHeight(content)<180) return NO;
    CGFloat insetY=CGRectGetHeight(content)*.23;
    CGRect leftZone=CGRectMake(CGRectGetMinX(content),CGRectGetMinY(content)+insetY,
                               MIN(44,CGRectGetWidth(content)*.14),CGRectGetHeight(content)-2*insetY);
    return CGRectContainsPoint(leftZone,[touch locationInView:host]);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    // Do not require a system or third-party recognizer to fail.
    (void)other;
    return [self.axs_systemmonitor_homeSwipes containsObject:gesture];
}
- (void)axs_systemmonitor_homeSwiped:(UISwipeGestureRecognizer *)sender {
    if (![self.axs_systemmonitor_homeSwipes containsObject:sender] || sender.state!=UIGestureRecognizerStateRecognized ||
        ![self axs_systemmonitor_homeWindow] || ![[AxsSystemMonitorConfig axs_systemmonitor_shared] axs_systemmonitor_isEnabled]) return;
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (self.axs_systemmonitor_lastToggle && now-self.axs_systemmonitor_lastToggle<.6) return;
    self.axs_systemmonitor_lastToggle=now;
    if (self.axs_systemmonitor_visible) [self axs_systemmonitor_hide:YES];
    else [self axs_systemmonitor_show];
}
- (void)axs_systemmonitor_setDeviceRefresh:(BOOL)device {
    [self.axs_systemmonitor_liveTimer invalidate]; self.axs_systemmonitor_liveTimer=nil;
    if (!device || !self.axs_systemmonitor_visible) return;
    __weak typeof(self) weakSelf=self;
    self.axs_systemmonitor_liveTimer=[NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
        AxsSystemMonitorCoordinator *c=weakSelf;
        if (!c.axs_systemmonitor_visible) { [t invalidate]; return; }
        if (![c axs_systemmonitor_homeWindow]) { [c axs_systemmonitor_hide:NO]; return; }
        [c.axs_systemmonitor_overlay axs_systemmonitor_refreshDevice];
    }];
    self.axs_systemmonitor_liveTimer.tolerance=.18;
}
- (void)axs_systemmonitor_show {
    UIWindow *window=[self axs_systemmonitor_homeWindow];
    if (!window || ![[AxsSystemMonitorConfig axs_systemmonitor_shared] axs_systemmonitor_isEnabled]) return;
    UIView *host=self.axs_systemmonitor_home.view;
    if (!self.axs_systemmonitor_overlay) {
        self.axs_systemmonitor_overlay=[[AxsSystemMonitorOverlay alloc] initWithFrame:host.bounds];
        self.axs_systemmonitor_overlay.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        self.axs_systemmonitor_configScale=axs_systemmonitor_setting(@"scale",.9,.55,1.35);
        self.axs_systemmonitor_overlay.axs_systemmonitor_scale=self.axs_systemmonitor_configScale;
        __weak typeof(self) weakSelf=self;
        self.axs_systemmonitor_overlay.axs_systemmonitor_onInteraction=^(BOOL holding){
            if (holding) { [weakSelf.axs_systemmonitor_dismissTimer invalidate]; weakSelf.axs_systemmonitor_dismissTimer=nil; }
            else [weakSelf axs_systemmonitor_scheduleHide];
        };
        self.axs_systemmonitor_overlay.axs_systemmonitor_onPageChange=^(BOOL device){
            [weakSelf axs_systemmonitor_setDeviceRefresh:device];
            [weakSelf axs_systemmonitor_scheduleHide];
        };
    }
    AxsSystemMonitorOverlay *overlay=self.axs_systemmonitor_overlay;
    ++self.axs_systemmonitor_visibilityToken;
    [overlay.layer removeAllAnimations];
    overlay.frame=host.bounds; overlay.alpha=0; overlay.userInteractionEnabled=YES;
    if (overlay.superview!=host) [host addSubview:overlay];
    else [host bringSubviewToFront:overlay];
    self.axs_systemmonitor_visible=YES;
    [overlay axs_systemmonitor_showDevice:NO];
    [self axs_systemmonitor_render];
    CGFloat opacity=axs_systemmonitor_setting(@"opacity",1,.55,1);
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled()?0:.20 animations:^{ overlay.alpha=opacity; }];
    [self axs_systemmonitor_scheduleHide];
}
- (void)axs_systemmonitor_scheduleHide {
    [self.axs_systemmonitor_dismissTimer invalidate]; self.axs_systemmonitor_dismissTimer=nil;
    if (!self.axs_systemmonitor_visible) return;
    NSTimeInterval delay=axs_systemmonitor_setting(@"dismissSeconds",10,3,60);
    __weak typeof(self) weakSelf=self;
    NSTimer *timer=[NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer *t){ [weakSelf axs_systemmonitor_hide:YES]; }];
    self.axs_systemmonitor_dismissTimer=timer;
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
}
- (void)axs_systemmonitor_hide:(BOOL)animated {
    [self.axs_systemmonitor_dismissTimer invalidate]; self.axs_systemmonitor_dismissTimer=nil;
    self.axs_systemmonitor_visible=NO;
    [self axs_systemmonitor_setDeviceRefresh:NO];
    NSUInteger token=++self.axs_systemmonitor_visibilityToken;
    AxsSystemMonitorOverlay *overlay=self.axs_systemmonitor_overlay;
    overlay.userInteractionEnabled=NO;
    if (!overlay.superview) return;
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) { [overlay.layer removeAllAnimations]; [overlay removeFromSuperview]; return; }
    [UIView animateWithDuration:.28 animations:^{ overlay.alpha=0; } completion:^(BOOL finished){
        if (token==self.axs_systemmonitor_visibilityToken) [overlay removeFromSuperview];
    }];
}
- (void)axs_systemmonitor_manageSampling:(BOOL)enabled {
    // SpringBoard itself samples even in other applications; no independent daemon.
    // Suspension or process death may interrupt the timer. The sampler drops long gaps.
    if (enabled) [self axs_systemmonitor_start]; else [self axs_systemmonitor_stop];
}
@end
