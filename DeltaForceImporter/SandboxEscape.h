#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

BOOL SEInit(NSString ** _Nullable err);
BOOL SEGrantPath(NSString *targetPath, NSString ** _Nullable err);
NSString * _Nullable SEResolvePaksDir(NSString ** _Nullable err);

NS_ASSUME_NONNULL_END
