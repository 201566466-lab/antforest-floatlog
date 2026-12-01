//
//  AFLogBridge.m
//  AntForestFloatLog · 支付宝端
//
//  只做一件事：把日志快照写到「跨进程可读」的共享文件 + 发 Darwin 通知。
//  不 hook、不改动 AntForestManager 的任何收取逻辑；任何异常都静默吞掉。
//

#import "AFLogBridge.h"
#import <notify.h>

// 两端必须保持一致的通知名与路径
NSString * const AFLogDarwinNotifyName = @"com.tt.antforest.floatlog.update";

// 共享文件候选路径（越狱环境下两个进程都能访问）；写入时依次尝试
static NSArray<NSString *> *AFLogSharedPaths(void) {
    static NSArray *paths = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray *m = [NSMutableArray array];
        NSString *home = NSHomeDirectory();
        // 越狱(rootful/rootless)下 SpringBoard 与 TrollStore 支付宝均可读写
        [m addObject:@"/var/mobile/Library/AntForestFloatLog/logs.json"];
        [m addObject:@"/tmp/antforest_floatlog.json"];
        if (home.length) {
            [m addObject:[home stringByAppendingPathComponent:@"Library/AntForestFloatLog/logs.json"]];
        }
        paths = [m copy];
    });
    return paths;
}

@implementation AFLogBridge

+ (void)publishLogs:(NSArray<NSString *> *)logs today:(long long)today total:(long long)total {
    if (!logs.count) return;

    @try {
        // 控制体积：最多保留最近 40 条
        NSUInteger cap = MIN(logs.count, 40);
        NSArray *tail = [logs subarrayWithRange:NSMakeRange(logs.count - cap, cap)];

        NSDictionary *payload = @{
            @"version": @1,
            @"ts": @((long long)[[NSDate date] timeIntervalSince1970]),
            @"today": @(today),
            @"total": @(total),
            @"logs": tail
        };

        NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
        if (!data) return;

        for (NSString *path in AFLogSharedPaths()) {
            @try {
                NSString *dir = [path stringByDeletingLastPathComponent];
                [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                          withIntermediateDirectories:YES
                                                           attributes:nil
                                                                error:nil];
                // 放宽权限，保证 mobile 身份的 SpringBoard 可读
                [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @(0644)}
                                                 ofItemAtPath:dir error:nil];
                if ([data writeToFile:path atomically:YES]) {
                    [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @(0644)}
                                                     ofItemAtPath:path error:nil];
                    // 告诉 SpringBoard 去哪个路径读（写在同目录的指针文件，两端约定）
                    NSString *pointer = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"active.path"];
                    [path writeToFile:pointer atomically:YES encoding:NSUTF8StringEncoding error:nil];
                    notify_post(AFLogDarwinNotifyName.UTF8String);
                    return; // 写成功即停止
                }
            } @catch (NSException *e) {
                continue;
            }
        }
    } @catch (NSException *e) {
        // 共享失败绝不影响收取主流程
    }
}

@end
