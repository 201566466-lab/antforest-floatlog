//
//  AFLogFloatView.h
//  AntForestFloatLog · SpringBoard 悬浮窗
//

#import <UIKit/UIKit.h>

@interface AFLogFloatView : UIView

/// 从共享文件重新读取日志并刷新（Darwin 通知 / 定时轮询都会调用）
- (void)reloadLogs;

/// 展开/折叠切换
- (void)toggleFold;

/// 从 NSUserDefaults 恢复上次拖动的位置（addSubview 后调用）
- (void)restorePosition;

@end
