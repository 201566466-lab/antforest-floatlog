//
//  AFLogBridge.h
//  AntForestFloatLog · 支付宝端
//
//  作用：把 AntForestManager.logRecord 的快照发布到「跨进程共享文件」，
//        并发送 Darwin 通知，供 SpringBoard 悬浮窗进程读取刷新。
//
//  设计原则：只读 logRecord，不改动任何收取逻辑；发布失败静默，绝不影响主流程。
//

#import <Foundation/Foundation.h>

@interface AFLogBridge : NSObject

/// 发布一份日志快照（写共享 JSON + notify_post）
/// @param logs     最近若干条日志（数组末尾为最新），建议直接传 logRecord 的 copy
/// @param today    今日累计克数
/// @param total    历史累计克数（单位 g）
+ (void)publishLogs:(NSArray<NSString *> *)logs today:(long long)today total:(long long)total;

@end
