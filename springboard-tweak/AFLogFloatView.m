//
//  AFLogFloatView.m
//  AntForestFloatLog · SpringBoard 悬浮窗
//
//  纯 UIKit 实现，紧凑绿色主题，展开/折叠两态，可拖动。
//  数据来自支付宝端 AFLogBridge 写入的共享 JSON。
//

#import "AFLogFloatView.h"
#import <notify.h>

static NSString * const kAFNotifyName  = @"com.tt.antforest.floatlog.update";
static NSString * const kFoldKey       = @"com.tt.antforest.floatlog.folded";
static NSString * const kPosXKey       = @"com.tt.antforest.floatlog.posx";
static NSString * const kPosYKey       = @"com.tt.antforest.floatlog.posy";

@interface AFLogFloatView () <UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView      *card;
@property (nonatomic, strong) UIView      *titleBar;
@property (nonatomic, strong) UILabel     *titleLabel;
@property (nonatomic, strong) UILabel     *todayBadge;
@property (nonatomic, strong) UILabel     *totalBadge;
@property (nonatomic, strong) UIButton    *foldButton;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView      *collapsedChip;
@property (nonatomic, strong) UILabel     *chipLabel;
@property (nonatomic, strong) NSArray<NSString *> *logs;
@property (nonatomic, assign) BOOL folded;
@end

@implementation AFLogFloatView

static CGFloat const kExpandedW = 300.0;
static CGFloat const kExpandedH = 430.0;
static CGFloat const kChipW     = 132.0;
static CGFloat const kChipH     = 40.0;
static CGFloat const kEdge      = 10.0;

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = UIColor.clearColor;
    self.folded = [[NSUserDefaults standardUserDefaults] boolForKey:kFoldKey];
    self.logs = @[];

    [self buildCard];
    [self buildCollapsedChip];
    [self applyFoldStateAnimated:NO];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)];
    pan.delegate = self;
    [self addGestureRecognizer:pan];

    //  Darwin 通知：支付宝写完日志立刻刷新
    static int token = 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        notify_register_dispatch(kAFNotifyName.UTF8String, &token, dispatch_get_main_queue(), ^(int t) {
            [[NSNotificationCenter defaultCenter] postNotificationName:@"AFLogFloatRefresh" object:nil];
        });
    });
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadLogs)
                                                 name:@"AFLogFloatRefresh"
                                               object:nil];

    // 定时轮询兜底（防通知丢失 / 进程刚启动）
    [NSTimer scheduledTimerWithTimeInterval:2.0
                                     target:self
                                   selector:@selector(reloadLogs)
                                   userInfo:nil
                                    repeats:YES];

    [self reloadLogs];
    return self;
}

#pragma mark - UI 构建

- (void)buildCard {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kExpandedW, kExpandedH)];
    card.backgroundColor = [UIColor colorWithRed:0.97 green:0.99 blue:0.97 alpha:0.97];
    card.layer.cornerRadius = 16;
    card.layer.shadowColor = UIColor.blackColor.CGColor;
    card.layer.shadowOpacity = 0.18;
    card.layer.shadowRadius = 10;
    card.layer.shadowOffset = CGSizeMake(0, 3);
    card.clipsToBounds = NO;
    [self addSubview:card];
    self.card = card;

    UIView *titleBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kExpandedW, 52)];
    titleBar.backgroundColor = [UIColor colorWithRed:0.06 green:0.35 blue:0.20 alpha:1.0];
    titleBar.layer.cornerRadius = 16;
    titleBar.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    [card addSubview:titleBar];
    self.titleBar = titleBar;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"收取记录";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont boldSystemFontOfSize:16];
    [titleBar addSubview:title];
    self.titleLabel = title;

    UIButton *fold = [UIButton buttonWithType:UIButtonTypeSystem];
    [fold setTitle:@"—" forState:UIControlStateNormal];
    [fold setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    fold.titleLabel.font = [UIFont boldSystemFontOfSize:20];
    [fold addTarget:self action:@selector(toggleFold) forControlEvents:UIControlEventTouchUpInside];
    [titleBar addSubview:fold];
    self.foldButton = fold;

    UIView *stats = [[UIView alloc] initWithFrame:CGRectMake(0, 52, kExpandedW, 46)];
    stats.backgroundColor = [UIColor colorWithRed:0.91 green:0.96 blue:0.92 alpha:1.0];
    [card addSubview:stats];

    UILabel *today = [[UILabel alloc] init];
    today.text = @"今日 —";
    today.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    today.textColor = [UIColor colorWithRed:0.06 green:0.35 blue:0.20 alpha:1.0];
    [stats addSubview:today];
    self.todayBadge = today;

    UILabel *total = [[UILabel alloc] init];
    total.text = @"累计 —";
    total.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    total.textColor = [UIColor colorWithRed:0.06 green:0.35 blue:0.20 alpha:1.0];
    [stats addSubview:total];
    self.totalBadge = total;

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectMake(0, 98, kExpandedW, kExpandedH - 98)
                                                   style:UITableViewStylePlain];
    tv.dataSource = self;
    tv.delegate = self;
    tv.backgroundColor = UIColor.clearColor;
    tv.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    tv.rowHeight = 52;
    tv.showsVerticalScrollIndicator = YES;
    tv.bounces = NO;
    tv.userInteractionEnabled = YES; // 允许表格滚动；window hitTest 已做区域判断
    [tv registerClass:UITableViewCell.class forCellReuseIdentifier:@"logcell"];
    [card addSubview:tv];
    self.tableView = tv;

    // 手动布局约束（用 frame，避免 Auto Layout 与手动拖动冲突）
    title.translatesAutoresizingMaskIntoConstraints = NO;
    fold.translatesAutoresizingMaskIntoConstraints = NO;
    today.translatesAutoresizingMaskIntoConstraints = NO;
    total.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:titleBar.leadingAnchor constant:14],
        [title.centerYAnchor constraintEqualToAnchor:titleBar.centerYAnchor],
        [fold.trailingAnchor constraintEqualToAnchor:titleBar.trailingAnchor constant:-12],
        [fold.centerYAnchor constraintEqualToAnchor:titleBar.centerYAnchor],
        [fold.widthAnchor constraintEqualToConstant:32],
        [today.leadingAnchor constraintEqualToAnchor:stats.leadingAnchor constant:14],
        [today.centerYAnchor constraintEqualToAnchor:stats.centerYAnchor],
        [total.trailingAnchor constraintEqualToAnchor:stats.trailingAnchor constant:-14],
        [total.centerYAnchor constraintEqualToAnchor:stats.centerYAnchor],
    ]];
}

- (void)buildCollapsedChip {
    UIView *chip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kChipW, kChipH)];
    chip.backgroundColor = [UIColor colorWithRed:0.06 green:0.35 blue:0.20 alpha:0.94];
    chip.layer.cornerRadius = kChipH / 2;
    chip.layer.shadowColor = UIColor.blackColor.CGColor;
    chip.layer.shadowOpacity = 0.2;
    chip.layer.shadowRadius = 6;
    chip.layer.shadowOffset = CGSizeMake(0, 2);

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleFold)];
    [chip addGestureRecognizer:tap];
    chip.userInteractionEnabled = YES;

    UILabel *label = [[UILabel alloc] init];
    label.text = @"收取记录";
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    label.textAlignment = NSTextAlignmentCenter;
    label.frame = chip.bounds;
    [chip addSubview:label];
    self.chipLabel = label;

    [self addSubview:chip];
    self.collapsedChip = chip;
}

#pragma mark - 折叠 / 展开

- (void)toggleFold {
    self.folded = !self.folded;
    [[NSUserDefaults standardUserDefaults] setBool:self.folded forKey:kFoldKey];
    [self applyFoldStateAnimated:YES];
}

- (void)applyFoldStateAnimated:(BOOL)animated {
    void (^block)(void) = ^{
        self.card.hidden = self.folded;
        self.collapsedChip.hidden = !self.folded;
        CGSize target = self.folded ? CGSizeMake(kChipW, kChipH) : CGSizeMake(kExpandedW, kExpandedH);
        CGRect f = self.frame;
        f.size = target;
        self.frame = f;
        [self clampToScreen];
    };
    if (animated) {
        [UIView animateWithDuration:0.22 animations:block];
    } else {
        block();
    }
}

#pragma mark - 数据

- (NSString *)resolveSharedPath {
    NSArray *dirs = @[
        @"/var/mobile/Library/AntForestFloatLog",
        @"/tmp"
    ];
    for (NSString *dir in dirs) {
        NSString *pointer = [dir stringByAppendingPathComponent:@"active.path"];
        NSString *p = [NSString stringWithContentsOfFile:pointer encoding:NSUTF8StringEncoding error:nil];
        if (p.length && [[NSFileManager defaultManager] fileExistsAtPath:p]) return p;
        NSString *direct = [dir stringByAppendingPathComponent:@"logs.json"];
        if ([[NSFileManager defaultManager] fileExistsAtPath:direct]) return direct;
    }
    return nil;
}

- (void)reloadLogs {
    NSString *path = [self resolveSharedPath];
    if (!path) return;
    @try {
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data) return;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:NSDictionary.class]) return;

        NSArray *logs = json[@"logs"];
        self.logs = [logs isKindOfClass:NSArray.class] ? logs : @[];

        long long today = [json[@"today"] longLongValue];
        long long total = [json[@"total"] longLongValue];
        self.todayBadge.text = [NSString stringWithFormat:@"今日 %lld g", today];
        if (total >= 1000) {
            self.totalBadge.text = [NSString stringWithFormat:@"累计 %.2f kg", total / 1000.0];
        } else {
            self.totalBadge.text = [NSString stringWithFormat:@"累计 %lld g", total];
        }
        self.chipLabel.text = [NSString stringWithFormat:@"收取 %lld g", today];
        [self.tableView reloadData];
    } @catch (NSException *e) {
        // 读取失败保持旧数据
    }
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.logs.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"logcell" forIndexPath:indexPath];
    NSString *raw = self.logs[indexPath.row];
    NSArray *lines = [raw componentsSeparatedByString:@"\n"];
    NSString *time = lines.firstObject ?: @"";
    NSString *body = lines.count > 1 ? [[lines subarrayWithRange:NSMakeRange(1, lines.count - 1)] componentsJoinedByString:@" "] : @"";

    UILabel *timeL = [cell.contentView viewWithTag:1];
    UILabel *bodyL = [cell.contentView viewWithTag:2];
    if (!timeL) {
        timeL = [[UILabel alloc] initWithFrame:CGRectMake(12, 5, kExpandedW - 24, 16)];
        timeL.tag = 1;
        timeL.font = [UIFont systemFontOfSize:11];
        timeL.textColor = [UIColor colorWithRed:0.40 green:0.45 blue:0.42 alpha:1.0];
        [cell.contentView addSubview:timeL];
        bodyL = [[UILabel alloc] initWithFrame:CGRectMake(12, 23, kExpandedW - 24, 25)];
        bodyL.tag = 2;
        bodyL.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        bodyL.textColor = [UIColor colorWithRed:0.08 green:0.20 blue:0.14 alpha:1.0];
        bodyL.numberOfLines = 1;
        [cell.contentView addSubview:bodyL];
    }
    timeL.text = time;
    bodyL.text = body.length ? body : raw;
    cell.backgroundColor = UIColor.clearColor;
    return cell;
}

#pragma mark - 拖动

- (void)onPan:(UIPanGestureRecognizer *)gesture {
    CGPoint delta = [gesture translationInView:self.superview];
    CGPoint center = self.center;
    center.x += delta.x;
    center.y += delta.y;
    self.center = center;
    [gesture setTranslation:CGPointZero inView:self.superview];
    [self clampToScreen];

    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setFloat:self.center.x forKey:kPosXKey];
        [ud setFloat:self.center.y forKey:kPosYKey];
    }
}

- (void)clampToScreen {
    UIView *superV = self.superview;
    if (!superV) return;
    CGFloat w = superV.bounds.size.width;
    CGFloat h = superV.bounds.size.height;
    CGFloat halfW = self.bounds.size.width / 2;
    CGFloat halfH = self.bounds.size.height / 2;
    self.center = CGPointMake(MIN(MAX(self.center.x, halfW + kEdge), w - halfW - kEdge),
                              MIN(MAX(self.center.y, halfH + 40), h - halfH - kEdge));
}

- (void)restorePosition {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    CGFloat x = [ud floatForKey:kPosXKey];
    CGFloat y = [ud floatForKey:kPosYKey];
    UIView *superV = self.superview;
    if (x > 0 && y > 0 && superV) {
        self.center = CGPointMake(x, y);
    } else if (superV) {
        self.center = CGPointMake(superV.bounds.size.width - kExpandedW / 2 - 20, 150);
    }
    [self clampToScreen];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    // 表格滚动优先于拖动
    if ([touch.view isDescendantOfView:self.tableView]) return NO;
    return YES;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
