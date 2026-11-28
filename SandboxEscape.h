//
//  SandboxEscape.h (v2)
//
#import <Foundation/Foundation.h>

/// 初始化（加载私有符号）。失败返回 NO，原因通过 err 带回
BOOL SEInit(NSString **err);

/// 为目标路径申请沙盒扩展。失败返回 NO
BOOL SEGrantPath(NSString *targetPath, NSString **err);

/// 找三角洲的 paks 目录（内部会自动对 Bundle 根目录申请扩展）
NSString *SEResolvePaksDir(NSString **err);

/// 列出目录内容（会自动先申请扩展）
NSArray<NSString *> *SEListDir(NSString *dir);

/// 上一次的错误原因
NSString *SELastError(void);

/// 打印运行时 entitlements（诊断用，判断 App Group 有没有被签名工具保留）
NSString *SEDumpEntitlements(void);

/// 签名真正授予的 App Group（没有返回 nil）
NSString *SEAppGroupID(void);
