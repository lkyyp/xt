#import "AxsSystemMonitorCard.h"
#import "AxsSystemMonitorDevice.h"
#import <math.h>
#import <QuartzCore/QuartzCore.h>

static NSString *axs_systemmonitor_bytes(id value) {
    if (![value isKindOfClass:NSNumber.class]) return @"--";
    double n=[value doubleValue];
    if (n>=1e9) return [NSString stringWithFormat:@"%.2f GB",n/1e9];
    if (n>=1e6) return [NSString stringWithFormat:@"%.1f MB",n/1e6];
    if (n>=1e3) return [NSString stringWithFormat:@"%.1f KB",n/1e3];
    return [NSString stringWithFormat:@"%.0f B",n];
}
static double axs_systemmonitor_total(NSArray *v,NSUInteger index) {
    return v.count>=index+2?[v[index] doubleValue]+[v[index+1] doubleValue]:0;
}
static UIColor *axs_systemmonitor_upload(void) { return [UIColor colorWithRed:1 green:.27 blue:.45 alpha:1]; }
static UIColor *axs_systemmonitor_download(void) { return [UIColor colorWithRed:.43 green:.37 blue:.99 alpha:1]; }
@interface AxsSystemMonitorChart : UIView
@property(nonatomic,copy) NSArray *axs_systemmonitor_history;
@property(nonatomic) NSUInteger axs_systemmonitor_offset;
@end
@implementation AxsSystemMonitorChart
- (void)drawRect:(CGRect)rect {
    NSArray *history=self.axs_systemmonitor_history;
    if (!history.count) return;
    CGFloat w=self.bounds.size.width/history.count,h=self.bounds.size.height;
    double maximum=1;
    for (id v in history) if ([v isKindOfClass:NSArray.class]) maximum=MAX(maximum,axs_systemmonitor_total(v,self.axs_systemmonitor_offset));
    for (NSUInteger i=0;i<history.count;i++) {
        id v=history[i]; CGFloat x=i*w+w*.15;
        if (![v isKindOfClass:NSArray.class]) {
            [UIColor.tertiaryLabelColor setFill]; UIRectFill(CGRectMake(x,h-1,w*.7,1)); continue;
        }
        CGFloat down=[v[self.axs_systemmonitor_offset] doubleValue]/maximum*h;
        CGFloat up=[v[self.axs_systemmonitor_offset+1] doubleValue]/maximum*h;
        [axs_systemmonitor_download() setFill]; UIRectFill(CGRectMake(x,h-down,w*.7,down));
        [axs_systemmonitor_upload() setFill]; UIRectFill(CGRectMake(x,h-down-up,w*.7,up));
    }
}
@end
@interface AxsSystemMonitorCard ()
@property(nonatomic,strong) NSMutableDictionary<NSString *,UILabel *> *axs_systemmonitor_labels;
@property(nonatomic,strong) AxsSystemMonitorChart *axs_systemmonitor_cellular;
@property(nonatomic,strong) AxsSystemMonitorChart *axs_systemmonitor_wifi;
@property(nonatomic,strong) UIProgressView *axs_systemmonitor_disk;
@end
@implementation AxsSystemMonitorCard
- (UILabel *)axs_systemmonitor_label:(NSString *)key text:(NSString *)text frame:(CGRect)frame size:(CGFloat)size bold:(BOOL)bold {
    UILabel *l=[[UILabel alloc] initWithFrame:frame];
    l.text=text; l.font=[UIFont systemFontOfSize:size weight:bold?UIFontWeightSemibold:UIFontWeightRegular];
    l.textColor=UIColor.labelColor; l.adjustsFontSizeToFitWidth=YES; l.minimumScaleFactor=.65;
    self.axs_systemmonitor_labels[key]=l; [self addSubview:l]; return l;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.backgroundColor=UIColor.clearColor;
        self.layer.cornerRadius=23; self.layer.cornerCurve=kCACornerCurveContinuous;
        self.layer.borderWidth=.7; self.layer.borderColor=UIColor.separatorColor.CGColor; self.clipsToBounds=YES;
        UIVisualEffectView *blur=[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        blur.frame=self.bounds; blur.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight; [self addSubview:blur];
        _axs_systemmonitor_labels=[NSMutableDictionary dictionary];
        [self axs_systemmonitor_label:@"head1" text:@"蜂窝流量 · 今日" frame:CGRectMake(15,12,140,18) size:12 bold:YES];
        [self axs_systemmonitor_label:@"head2" text:@"蜂窝流量 · 本月" frame:CGRectMake(175,12,140,18) size:12 bold:YES];
        [self axs_systemmonitor_label:@"today" text:@"--" frame:CGRectMake(15,32,145,35) size:28 bold:YES];
        [self axs_systemmonitor_label:@"cycle" text:@"--" frame:CGRectMake(175,32,145,35) size:28 bold:YES];
        [self axs_systemmonitor_label:@"quota1" text:@"--" frame:CGRectMake(15,68,145,17) size:13 bold:NO];
        [self axs_systemmonitor_label:@"quota2" text:@"--" frame:CGRectMake(175,68,145,17) size:13 bold:NO];
        [self axs_systemmonitor_label:@"cell" text:@"蜂窝 · 最近24小时" frame:CGRectMake(15,91,210,15) size:11 bold:YES];
        UILabel *legend=[self axs_systemmonitor_label:@"legend" text:@"■ 上传  ■ 下载" frame:CGRectMake(225,91,98,15) size:11 bold:NO];
        NSMutableAttributedString *at=[[NSMutableAttributedString alloc] initWithString:legend.text];
        [at addAttribute:NSForegroundColorAttributeName value:axs_systemmonitor_upload() range:NSMakeRange(0,1)];
        [at addAttribute:NSForegroundColorAttributeName value:axs_systemmonitor_download() range:NSMakeRange(6,1)]; legend.attributedText=at;
        _axs_systemmonitor_cellular=[[AxsSystemMonitorChart alloc] initWithFrame:CGRectMake(15,109,310,34)];
        _axs_systemmonitor_cellular.backgroundColor=UIColor.clearColor; [self addSubview:_axs_systemmonitor_cellular];
        [self axs_systemmonitor_label:@"wifi" text:@"Wi-Fi · 最近24小时" frame:CGRectMake(15,148,310,15) size:11 bold:YES];
        _axs_systemmonitor_wifi=[[AxsSystemMonitorChart alloc] initWithFrame:CGRectMake(15,166,310,34)];
        _axs_systemmonitor_wifi.axs_systemmonitor_offset=2; _axs_systemmonitor_wifi.backgroundColor=UIColor.clearColor; [self addSubview:_axs_systemmonitor_wifi];
        [self axs_systemmonitor_label:@"axis" text:@"23h 前                           12h 前                            现在" frame:CGRectMake(15,201,310,13) size:10 bold:NO];
        [self axs_systemmonitor_label:@"batteryHeader" text:@"▣ 电池" frame:CGRectMake(15,220,145,20) size:16 bold:YES];
        [self axs_systemmonitor_label:@"memoryHeader" text:@"▤ 内存" frame:CGRectMake(175,220,145,20) size:16 bold:YES];
        NSArray *left=@[@"电量",@"容量",@"电压",@"健康值"],*right=@[@"物理",@"不活跃",@"空闲",@"工艺"];
        for (NSUInteger i=0;i<4;i++) {
            CGFloat y=246+i*19;
            [self axs_systemmonitor_label:[NSString stringWithFormat:@"left%lu",(unsigned long)i] text:left[i] frame:CGRectMake(15,y,60,17) size:12 bold:YES];
            UILabel *a=[self axs_systemmonitor_label:[NSString stringWithFormat:@"lv%lu",(unsigned long)i] text:@"--" frame:CGRectMake(78,y,79,17) size:13 bold:NO]; a.textAlignment=NSTextAlignmentRight;
            [self axs_systemmonitor_label:[NSString stringWithFormat:@"right%lu",(unsigned long)i] text:right[i] frame:CGRectMake(175,y,65,17) size:12 bold:YES];
            UILabel *b=[self axs_systemmonitor_label:[NSString stringWithFormat:@"rv%lu",(unsigned long)i] text:@"--" frame:CGRectMake(240,y,85,17) size:13 bold:NO]; b.textAlignment=NSTextAlignmentRight;
        }
        [self axs_systemmonitor_label:@"disk" text:@"存储 --" frame:CGRectMake(15,326,310,19) size:12 bold:YES];
        _axs_systemmonitor_disk=[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault]; _axs_systemmonitor_disk.frame=CGRectMake(15,349,310,4); _axs_systemmonitor_disk.progressTintColor=UIColor.labelColor; [self addSubview:_axs_systemmonitor_disk];
        UILabel *updated=[self axs_systemmonitor_label:@"updated" text:@"正在采样…" frame:CGRectMake(15,360,310,15) size:10 bold:NO]; updated.textAlignment=NSTextAlignmentCenter; updated.textColor=UIColor.secondaryLabelColor;
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection]; self.layer.borderColor=UIColor.separatorColor.CGColor; self.axs_systemmonitor_disk.progressTintColor=UIColor.labelColor;
}
- (void)axs_systemmonitor_update:(NSDictionary *)s battery:(float)battery dailyQuota:(double)d cycleQuota:(double)c {
    NSDictionary *l=self.axs_systemmonitor_labels;
    double today=axs_systemmonitor_total(s[@"today"],0),cycle=axs_systemmonitor_total(s[@"cycle"],0);
    ((UILabel *)l[@"today"]).text=axs_systemmonitor_bytes(@(today)); ((UILabel *)l[@"cycle"]).text=axs_systemmonitor_bytes(@(cycle));
    ((UILabel *)l[@"quota1"]).text=d>0?[NSString stringWithFormat:@"%.1f GB (%.0f%%)",d,today/(d*1e9)*100]:@"未设配额";
    ((UILabel *)l[@"quota2"]).text=c>0?[NSString stringWithFormat:@"%.1f GB (%.0f%%)",c,cycle/(c*1e9)*100]:@"未设配额";
    ((UILabel *)l[@"quota1"]).textColor=d>0&&today>d*1e9?UIColor.systemRedColor:UIColor.labelColor;
    ((UILabel *)l[@"quota2"]).textColor=c>0&&cycle>c*1e9?UIColor.systemRedColor:UIColor.labelColor;
    self.axs_systemmonitor_cellular.axs_systemmonitor_history=s[@"history"]; self.axs_systemmonitor_wifi.axs_systemmonitor_history=s[@"history"];
    [self.axs_systemmonitor_cellular setNeedsDisplay]; [self.axs_systemmonitor_wifi setNeedsDisplay];
    ((UILabel *)l[@"lv0"]).text=battery>=0 && battery<=1?[NSString stringWithFormat:@"%.0f%%",battery*100]:@"--";
    NSDictionary *details=s[@"battery"];
    NSNumber *full=details[@"capacity"], *volts=details[@"volts"], *health=details[@"healthEstimate"];
    if (full && battery>=0 && battery<=1) ((UILabel *)l[@"lv0"]).text=[NSString stringWithFormat:@"≈%.0f mAh · %.0f%%",full.doubleValue*battery,battery*100];
    ((UILabel *)l[@"lv1"]).text=full?[NSString stringWithFormat:@"%.0f mAh",full.doubleValue]:@"--";
    ((UILabel *)l[@"lv2"]).text=volts?[NSString stringWithFormat:@"%.2f V",volts.doubleValue]:@"--";
    ((UILabel *)l[@"lv3"]).text=health?[NSString stringWithFormat:@"≈%.0f%%",health.doubleValue]:@"--";
    ((UILabel *)l[@"rv3"]).text=s[@"memoryTechnology"]?:@"--";
    NSDictionary *m=s[@"memory"]; ((UILabel *)l[@"rv0"]).text=axs_systemmonitor_bytes(m[@"physical"]); ((UILabel *)l[@"rv1"]).text=axs_systemmonitor_bytes(m[@"inactive"]); ((UILabel *)l[@"rv2"]).text=axs_systemmonitor_bytes(m[@"free"]);
    NSDictionary *disk=s[@"disk"]; double total=[disk[NSFileSystemSize] doubleValue],free=[disk[NSFileSystemFreeSize] doubleValue];
    ((UILabel *)l[@"disk"]).text=total>0?[NSString stringWithFormat:@"存储：%@ 已用 · %@ 可用",axs_systemmonitor_bytes(@(MAX(0,total-free))),axs_systemmonitor_bytes(@(free))]:@"存储：--";
    self.axs_systemmonitor_disk.progress=total>0?MAX(0,MIN(1,(total-free)/total)):0;
    NSDateFormatter *formatter=[NSDateFormatter new]; formatter.dateFormat=@"MM-dd HH:mm";
    ((UILabel *)l[@"updated"]).text=[NSString stringWithFormat:@"更新 %@%@%@",[formatter stringFromDate:s[@"date"]],[s[@"sampled"] boolValue]?@"":@" · 基线/缺测",[s[@"saved"] boolValue]?@"":@" · 保存失败"];
}
@end
@interface AxsSystemMonitorOverlay () <UIGestureRecognizerDelegate>
@property(nonatomic,strong,readwrite) AxsSystemMonitorCard *axs_systemmonitor_card;
@property(nonatomic,strong) AxsSystemMonitorDeviceCard *axs_systemmonitor_device;
@property(nonatomic,strong) UIView *axs_systemmonitor_panel;
@property(nonatomic,strong) UISegmentedControl *axs_systemmonitor_tabs;
@property(nonatomic,strong) UIView *axs_systemmonitor_handle;
@property(nonatomic,strong) UIPanGestureRecognizer *axs_systemmonitor_dragGesture;
@property(nonatomic) CGPoint axs_systemmonitor_position;
@property(nonatomic) CGFloat axs_systemmonitor_startScale;
@end
@implementation AxsSystemMonitorOverlay
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        _axs_systemmonitor_scale=1; _axs_systemmonitor_position=CGPointMake(.5,.45);
        _axs_systemmonitor_panel=[[UIView alloc] initWithFrame:CGRectMake(0,0,340,433)];
        [self addSubview:_axs_systemmonitor_panel];
        _axs_systemmonitor_tabs=[[UISegmentedControl alloc] initWithItems:@[@"系统监控",@"设备信息"]];
        _axs_systemmonitor_tabs.frame=CGRectMake(48,9,244,32);
        _axs_systemmonitor_tabs.backgroundColor=UIColor.systemBackgroundColor;
        _axs_systemmonitor_tabs.selectedSegmentIndex=0;
        [_axs_systemmonitor_tabs addTarget:self action:@selector(axs_systemmonitor_tab:) forControlEvents:UIControlEventValueChanged];
        [_axs_systemmonitor_panel addSubview:_axs_systemmonitor_tabs];
        _axs_systemmonitor_card=[[AxsSystemMonitorCard alloc] initWithFrame:CGRectMake(0,48,340,385)];
        [_axs_systemmonitor_panel addSubview:_axs_systemmonitor_card];
        UIPanGestureRecognizer *pan=[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(axs_systemmonitor_drag:)];
        pan.maximumNumberOfTouches=1; pan.delegate=self; self.axs_systemmonitor_dragGesture=pan;
        _axs_systemmonitor_handle=[[UIView alloc] initWithFrame:CGRectMake(0,1,46,42)];
        UILabel *grip=[[UILabel alloc] initWithFrame:_axs_systemmonitor_handle.bounds];
        grip.text=@"•••"; grip.textAlignment=NSTextAlignmentCenter;
        grip.font=[UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        grip.textColor=UIColor.labelColor; grip.backgroundColor=UIColor.systemBackgroundColor;
        grip.layer.cornerRadius=12; grip.clipsToBounds=YES;
        grip.isAccessibilityElement=YES; grip.accessibilityLabel=@"拖动移动面板";
        [_axs_systemmonitor_handle addSubview:grip]; [_axs_systemmonitor_panel addSubview:_axs_systemmonitor_handle];
        [_axs_systemmonitor_handle addGestureRecognizer:pan];
        for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft),@(UISwipeGestureRecognizerDirectionRight)]) {
            UISwipeGestureRecognizer *swipe=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(axs_systemmonitor_swipe:)];
            swipe.direction=direction.unsignedIntegerValue; swipe.delegate=self;
            [_axs_systemmonitor_panel addGestureRecognizer:swipe];
        }
        UIPinchGestureRecognizer *pinch=[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(axs_systemmonitor_pinch:)];
        pinch.delegate=self; [_axs_systemmonitor_panel addGestureRecognizer:pinch];

    } return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (gesture==self.axs_systemmonitor_dragGesture) return YES;
    UIView *v=touch.view;
    return v!=self.axs_systemmonitor_tabs && ![v isDescendantOfView:self.axs_systemmonitor_tabs] &&
           v!=self.axs_systemmonitor_handle && ![v isDescendantOfView:self.axs_systemmonitor_handle];
}
- (void)axs_systemmonitor_swipe:(UISwipeGestureRecognizer *)g {
    [self axs_systemmonitor_showDevice:g.direction==UISwipeGestureRecognizerDirectionLeft];
}
- (void)axs_systemmonitor_tab:(UISegmentedControl *)sender {
    [self axs_systemmonitor_showDevice:sender.selectedSegmentIndex==1];
}
- (void)axs_systemmonitor_showDevice:(BOOL)device {
    self.axs_systemmonitor_tabs.selectedSegmentIndex=device?1:0;
    if (device && !self.axs_systemmonitor_device) {
        self.axs_systemmonitor_device=[[AxsSystemMonitorDeviceCard alloc] initWithFrame:CGRectMake(0,48,340,385)];
        [self.axs_systemmonitor_panel addSubview:self.axs_systemmonitor_device];
    }
    self.axs_systemmonitor_card.hidden=device;
    self.axs_systemmonitor_device.hidden=!device;
    if (device) [self axs_systemmonitor_refreshDevice];
    if (self.axs_systemmonitor_onPageChange) self.axs_systemmonitor_onPageChange(device);
}
- (void)axs_systemmonitor_refreshDevice {
    [self.axs_systemmonitor_device axs_systemmonitor_refreshDevice];
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit=[super hitTest:point withEvent:event]; return hit==self?nil:hit;
}
- (void)setAxs_systemmonitor_scale:(CGFloat)s { if (!isfinite(s)) return; _axs_systemmonitor_scale=MAX(.55,MIN(1.35,s)); [self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews]; CGRect b=CGRectInset(UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets),8,8);
    if (b.size.width<=0||b.size.height<=0) return;
    CGFloat scale=MIN(self.axs_systemmonitor_scale,MIN(b.size.width/340,b.size.height/433));
    self.axs_systemmonitor_panel.transform=CGAffineTransformMakeScale(scale,scale);
    CGFloat x=CGRectGetMinX(b)+CGRectGetWidth(b)*self.axs_systemmonitor_position.x;
    CGFloat y=CGRectGetMinY(b)+CGRectGetHeight(b)*self.axs_systemmonitor_position.y;
    CGFloat halfW=170*scale,halfH=216.5*scale;
    self.axs_systemmonitor_panel.center=CGPointMake(MAX(CGRectGetMinX(b)+halfW,MIN(x,CGRectGetMaxX(b)-halfW)),MAX(CGRectGetMinY(b)+halfH,MIN(y,CGRectGetMaxY(b)-halfH)));
}
- (void)axs_systemmonitor_safeAreaChanged { [self setNeedsLayout]; }
- (void)safeAreaInsetsDidChange { [super safeAreaInsetsDidChange]; [self axs_systemmonitor_safeAreaChanged]; }
- (void)axs_systemmonitor_interaction:(UIGestureRecognizer *)g {
    if (!self.axs_systemmonitor_onInteraction) return;
    if (g.state==UIGestureRecognizerStateBegan) self.axs_systemmonitor_onInteraction(YES);
    if (g.state==UIGestureRecognizerStateEnded || g.state==UIGestureRecognizerStateCancelled || g.state==UIGestureRecognizerStateFailed) self.axs_systemmonitor_onInteraction(NO);
}
- (void)axs_systemmonitor_drag:(UIPanGestureRecognizer *)g {
    [self axs_systemmonitor_interaction:g];
    if (g.state!=UIGestureRecognizerStateChanged) return;
    CGPoint p=[g translationInView:self]; [g setTranslation:CGPointZero inView:self];
    CGRect b=CGRectInset(UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets),8,8); if (b.size.width<=0||b.size.height<=0) return;
    CGPoint c=self.axs_systemmonitor_panel.center;
    self.axs_systemmonitor_position=CGPointMake(MAX(0,MIN(1,(c.x+p.x-CGRectGetMinX(b))/b.size.width)),MAX(0,MIN(1,(c.y+p.y-CGRectGetMinY(b))/b.size.height))); [self setNeedsLayout]; [self layoutIfNeeded];
}
- (void)axs_systemmonitor_pinch:(UIPinchGestureRecognizer *)g {
    [self axs_systemmonitor_interaction:g];
    if (g.state==UIGestureRecognizerStateBegan) self.axs_systemmonitor_startScale=self.axs_systemmonitor_scale;
    if (g.state==UIGestureRecognizerStateChanged) { self.axs_systemmonitor_scale=self.axs_systemmonitor_startScale*g.scale; [self layoutIfNeeded]; }
}
@end
