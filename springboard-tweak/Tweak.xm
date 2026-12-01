//
//  Tweak.xm
//  AntForestFloatLog · SpringBoard 注入主文件
//
//  作用：在 SpringBoard 进程创建常驻悬浮窗（跨 App 显示），
//        仅在悬浮窗矩形内接收触摸，其余区域全部穿透给下层 App。
//

#import <UIKit/UIKit.h>
#import "AFLogFloatView.h"

#pragma mark - 自定义 Window：区域外触摸穿透

@interface AFLogFloatWindow : UIWindow
@property (nonatomic, strong) AFLogFloatView *floatView;
@end

@implementation AFLogFloatWindow

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    // 高于普通 App 与状态栏，但低于系统通话/alert 之外的界面
    self.windowLevel = UIWindowLevelAlert + 1;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = YES;
    self.hidden = YES; // 等 SpringBoard 就绪后显示

    AFLogFloatView *fv = [[AFLogFloatView alloc] initWithFrame:CGRectZero];
    self.floatView = fv;
    [self addSubview:fv];
    [fv restorePosition];
    return self;
}

// 关键：只在 floatView 的可见区域内响应，其余穿透
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (!hit) return nil;

    // 折叠/展开时 floatView.frame 尺寸不同，用当前实际 frame 判断即可
    if (CGRectContainsPoint(self.floatView.frame, point)) {
        return hit;
    }
    return nil; // 区域外穿透给下层 App
}

@end

#pragma mark - 单例管理

static AFLogFloatWindow *floatWindow = nil;

static void AFEnsureFloatWindow(void) {
    if (floatWindow) return;
    floatWindow = [[AFLogFloatWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    floatWindow.hidden = NO;
}

#pragma mark - Hook SpringBoard

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    // 延迟确保 SpringBoard 的 window 层级就绪
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AFEnsureFloatWindow();
    });
}

%end

// 备用入口：若上面的 hook 未触发（部分系统版本），用 ctor 兜底
%ctor {
    %init;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AFEnsureFloatWindow();
    });
}
