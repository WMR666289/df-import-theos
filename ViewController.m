//
//  ViewController.m
//  三角洲 iOS 导入器 — UIKit 版（可在 Linux 交叉编译）
//
#import "ViewController.h"
#import "SandboxEscape.h"
#import <CommonCrypto/CommonDigest.h>
#import <sys/stat.h>
#import <unistd.h>
#import <dirent.h>

@interface ViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UILabel *lblDir;
@property (nonatomic, strong) UILabel *lblTarget;
@property (nonatomic, strong) UILabel *lblSrc;
@property (nonatomic, strong) UIProgressView *prog;
@property (nonatomic, strong) UILabel *lblProg;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UIButton *btnImport;
@property (nonatomic, strong) UIButton *btnRollback;
@property (nonatomic, strong) UITextField *pathField;
@property (nonatomic, copy)   NSString *paksDir;
@property (nonatomic, copy)   NSString *selectedTarget;
@property (nonatomic, copy)   NSString *srcPak;
@property (nonatomic, strong) NSArray<NSString *> *gamePaks;
@property (nonatomic, strong) NSArray<NSString *> *localPaks;
@property (nonatomic, assign) BOOL busy;
@end

@implementation ViewController

#pragma mark - 日志

- (void)log:(NSString *)fmt, ... {
    va_list ap;
    va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    dispatch_async(dispatch_get_main_queue(), ^{
        self.logView.text = [self.logView.text stringByAppendingFormat:@"%@\n", s];
        NSRange r = NSMakeRange(self.logView.text.length, 0);
        [self.logView scrollRangeToVisible:r];
    });
}

- (void)setBusy:(BOOL)b {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.busy = b;
        self.btnImport.enabled = !b;
        self.btnRollback.enabled = !b;
    });
}

#pragma mark - UI

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"三角洲 iOS 导入器";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    CGFloat y = 8;
    CGFloat w = self.view.bounds.size.width - 16;

    // 状态三行
    self.lblDir    = [self makeLabel:y]; y += 22;
    self.lblTarget = [self makeLabel:y]; y += 22;
    self.lblSrc    = [self makeLabel:y]; y += 26;

    // 按钮
    NSArray *titles = @[@"① 诊断", @"② 检测游戏目录", @"④ 一键导入", @"↩︎ 回滚"];
    NSMutableArray *btns = [NSMutableArray array];
    CGFloat bx = 8;
    for (NSString *t in titles) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:t forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        b.backgroundColor = [UIColor secondarySystemBackgroundColor];
        b.layer.cornerRadius = 7;
        CGFloat bw = (w - 24) / 4.0;
        b.frame = CGRectMake(bx, y, bw, 34);
        b.tag = btns.count;
        [b addTarget:self action:@selector(onButton:) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:b];
        [btns addObject:b];
        bx += bw + 8;
    }
    self.btnImport   = btns[2];
    self.btnRollback = btns[3];
    y += 42;

    // 进度
    self.prog = [[UIProgressView alloc] initWithFrame:CGRectMake(8, y, w, 4)];
    [self.view addSubview:self.prog];
    self.lblProg = [[UILabel alloc] initWithFrame:CGRectMake(8, y + 6, w, 18)];
    self.lblProg.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    self.lblProg.textColor = [UIColor secondaryLabelColor];
    [self.view addSubview:self.lblProg];
    y += 30;

    // 源 pak 路径输入框（巨魔脱沙盒，可以直接读任意路径）
    self.pathField = [[UITextField alloc] initWithFrame:CGRectMake(8, y, w, 30)];
    self.pathField.placeholder = @"/var/mobile/new.pak";
    self.pathField.text = @"/var/mobile/new.pak";
    self.pathField.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.pathField.borderStyle = UITextBorderStyleRoundedRect;
    self.pathField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.pathField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.pathField.returnKeyType = UIReturnKeyDone;
    self.pathField.delegate = (id)self;
    [self.view addSubview:self.pathField];
    y += 36;

    // 表：游戏里的 pak
    CGFloat th = 110;
    self.table = [[UITableView alloc] initWithFrame:CGRectMake(0, y, self.view.bounds.size.width, th)
                                              style:UITableViewStylePlain];
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.rowHeight = 30;
    [self.view addSubview:self.table];
    y += th + 4;

    // 日志
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(8, y, w, self.view.bounds.size.height - y - 8)];
    self.logView.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    self.logView.editable = NO;
    self.logView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    self.logView.layer.cornerRadius = 7;
    self.logView.text = @"(就绪)\n";
    self.logView.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.logView];

    [self refreshStatus];
}

- (UILabel *)makeLabel:(CGFloat)y {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(8, y, self.view.bounds.size.width - 16, 20)];
    l.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    l.textColor = [UIColor secondaryLabelColor];
    l.text = @"—";
    [self.view addSubview:l];
    return l;
}

- (void)refreshStatus {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.lblDir.text    = self.paksDir.length ? [@"目录 " stringByAppendingString:self.paksDir] : @"目录：未检测";
        self.lblTarget.text = self.selectedTarget.length ? [@"目标 " stringByAppendingString:self.selectedTarget] : @"目标：未选择";
        self.lblSrc.text    = self.srcPak.length
            ? [@"源   " stringByAppendingString:[self.srcPak lastPathComponent]]
            : @"源：把 pak 放进 App 的 Documents 目录后点这里刷新";
    });
}

- (void)onButton:(UIButton *)b {
    if (self.busy) return;
    @try {
        switch (b.tag) {
            case 0: [self doDiagnose]; break;
            case 1: [self doDetect];   break;
            case 2: [self doImport];   break;
            case 3: [self doRollback]; break;
        }
    } @catch (NSException *e) {
        [self log:@"‼️ 异常: %@ — %@", e.name, e.reason];
        [self log:@"%@", [e callStackSymbols]];
        [self setBusy:NO];
    }
}

#pragma mark - ① 诊断

- (void)doDiagnose {
    [self setBusy:YES];
    [self log:@"===== 诊断 ====="];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      @try {
        // 先报环境，方便判断走的是哪条路径
        NSOperatingSystemVersion osv = [[NSProcessInfo processInfo] operatingSystemVersion];
        [self log:@"系统: iOS %ld.%ld.%ld   机型: %@",
              (long)osv.majorVersion, (long)osv.minorVersion, (long)osv.patchVersion,
              [[UIDevice currentDevice] model]];

        BOOL canDirect = NO;
        {
            DIR *d = opendir("/private/var/containers/Bundle/Application");
            if (d) { closedir(d); canDirect = YES; }
        }
        [self log:@"权限: %@", canDirect ? @"已脱沙盒（TrollStore/越狱签名生效）"
                                        : @"仍有沙盒（普通签名，需要 worse_query 逃逸）"];

        [self log:@"-- 运行时 entitlements --"];
        [self log:@"%@", SEDumpEntitlements()];

        NSString *e = nil;
        if (SEInit(&e)) {
            [self log:@"✓ 私有符号加载成功"];
        } else {
            [self log:@"✗ 符号加载失败：%@", e];
            [self setBusy:NO];
            return;
        }

        [self log:@"-- 对 Bundle 根目录申请扩展 --"];
        NSString *e2 = nil;
        if (SEGrantPath(@"/private/var/containers/Bundle/Application", &e2)) {
            [self log:@"✓ Bundle 根目录可访问"];
        } else {
            [self log:@"✗ Bundle 扩展失败：%@", e2];
        }

        NSArray *l = SEListDir(@"/private/var/containers/Bundle/Application");
        [self log:@"-- Bundle 下共 %lu 项 --", (unsigned long)l.count];
        for (NSString *s in [l subarrayWithRange:NSMakeRange(0, MIN(10u, l.count))]) {
            [self log:@"   %@", s];
        }
      } @catch (NSException *e) {
        [self log:@"‼️ 诊断异常: %@ — %@", e.name, e.reason];
      }
        [self setBusy:NO];
    });
}

#pragma mark - ② 检测

- (void)doDetect {
    [self setBusy:YES];
    [self log:@"===== 检测游戏 ====="];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSString *e = nil;
        NSString *d = SEResolvePaksDir(&e);
        if (!d) {
            [self log:@"✗ 未找到：%@", e];
            [self setBusy:NO];
            return;
        }
        NSArray *items = SEListDir(d);
        NSMutableArray *paks = [NSMutableArray array];
        for (NSString *s in items) {
            if ([[s lowercaseString] hasSuffix:@".pak"]) [paks addObject:s];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.paksDir = d;
            self.gamePaks = [paks sortedArrayUsingSelector:@selector(compare:)];
            for (NSString *p in self.gamePaks) {
                if ([p containsString:@"pakchunk31"]) { self.selectedTarget = p; break; }
            }
            if (!self.selectedTarget.length && self.gamePaks.count) {
                self.selectedTarget = self.gamePaks.firstObject;
            }
            [self.table reloadData];
            [self refreshStatus];
        });
        [self log:@"✓ paks: %@", d];
        [self log:@"✓ pak 数量: %lu", (unsigned long)paks.count];
        [self log:@"  默认选中: %@", self.selectedTarget ?: @"无"];

        // 顺便列出 Documents 里的本地 pak
        NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSArray *dfiles = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:docs error:nil];
        NSMutableArray *lp = [NSMutableArray array];
        for (NSString *f in dfiles) {
            if ([[f lowercaseString] hasSuffix:@".pak"]) [lp addObject:f];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.localPaks = lp;
            if (!self.srcPak.length && lp.count) {
                self.srcPak = [docs stringByAppendingPathComponent:lp.firstObject];
            }
            [self.table reloadData];
            [self refreshStatus];
        });
        [self log:@"✓ Documents 里的 pak: %lu 个", (unsigned long)lp.count];

        NSString *typed = [self.pathField.text stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (typed.length) {
            BOOL ex = [[NSFileManager defaultManager] fileExistsAtPath:typed];
            NSDictionary *at = ex ? [[NSFileManager defaultManager] attributesOfItemAtPath:typed error:nil] : nil;
            if (ex) {
                unsigned long long sz = [at[NSFileSize] unsignedLongLongValue];
                [self log:@"✓ 路径框可用: %@  (%.1f MB)", typed, sz / 1048576.0];
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.srcPak = typed;
                    [self refreshStatus];
                });
            } else {
                [self log:@"✗ 路径框里的文件不存在: %@", typed];
            }
        }

        [self setBusy:NO];
    });
}

#pragma mark - md5 / 复制

- (NSString *)md5Of:(NSString *)path progress:(void (^)(double))cb {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) return nil;
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long total = [attr[NSFileSize] unsignedLongLongValue];
    unsigned long long done = 0;
    CC_MD5_CTX ctx;
    CC_MD5_Init(&ctx);
    while (1) {
        @autoreleasepool {
            NSData *d = [fh readDataOfLength:4 * 1024 * 1024];
            if (d.length == 0) break;
            CC_MD5_Update(&ctx, d.bytes, (CC_LONG)d.length);
            done += d.length;
            if (cb && total) cb((double)done / (double)total);
        }
    }
    [fh closeFile];
    unsigned char out[CC_MD5_DIGEST_LENGTH];
    CC_MD5_Final(out, &ctx);
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [s appendFormat:@"%02x", out[i]];
    return s;
}

- (BOOL)copyFrom:(NSString *)src to:(NSString *)dst {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:dst error:nil];
    [fm createFileAtPath:dst contents:nil attributes:nil];
    NSFileHandle *in = [NSFileHandle fileHandleForReadingAtPath:src];
    NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:dst];
    if (!in || !out) return NO;
    NSDictionary *attr = [fm attributesOfItemAtPath:src error:nil];
    unsigned long long total = [attr[NSFileSize] unsignedLongLongValue];
    unsigned long long done = 0;
    while (1) {
        @autoreleasepool {
            NSData *d = [in readDataOfLength:4 * 1024 * 1024];
            if (d.length == 0) break;
            [out writeData:d];
            done += d.length;
            double p = total ? (double)done / (double)total : 0;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.prog.progress = p;
                self.lblProg.text = [NSString stringWithFormat:@"%.1f%%", p * 100];
            });
        }
    }
    [in closeFile];
    [out closeFile];
    return done == total;
}

#pragma mark - ④ 导入

- (void)doImport {
    // 路径框优先
    NSString *typed = [self.pathField.text stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (typed.length && [[NSFileManager defaultManager] fileExistsAtPath:typed]) {
        self.srcPak = typed;
    }
    if (!self.paksDir.length || !self.selectedTarget.length || !self.srcPak.length) {
        [self log:@"✗ 目录/目标/源 还没齐"];
        if (typed.length && ![[NSFileManager defaultManager] fileExistsAtPath:typed]) {
            [self log:@"  路径框里的文件不存在: %@", typed];
        }
        return;
    }
    [self setBusy:YES];
    [self log:@"===== 开始导入 ====="];
    NSString *tgt = [self.paksDir stringByAppendingPathComponent:self.selectedTarget];
    NSString *src = self.srcPak;
    [self log:@"目标: %@", tgt];

    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];

        NSString *srcMd5 = [self md5Of:src progress:nil];
        if (!srcMd5) { [self log:@"✗ 读不到源 pak"]; [self setBusy:NO]; return; }
        [self log:@"源 md5: %@", srcMd5];

        NSString *e = nil;
        if (!SEGrantPath([tgt stringByDeletingLastPathComponent], &e)) {
            [self log:@"✗ 目标目录扩展失败：%@", e];
            [self setBusy:NO];
            return;
        }
        [self log:@"✓ 目标目录可写"];

        // 备份
        NSString *bak = [NSString stringWithFormat:@"%@.bak_%ld", tgt, (long)[[NSDate date] timeIntervalSince1970]];
        NSDictionary *orig = nil;
        if ([fm fileExistsAtPath:tgt]) {
            orig = [fm attributesOfItemAtPath:tgt error:nil];
            [fm removeItemAtPath:bak error:nil];
            if (![fm copyItemAtPath:tgt toPath:bak error:nil]) {
                [self log:@"✗ 备份失败，中止"];
                [self setBusy:NO];
                return;
            }
            [self log:@"✓ 已备份"];
        }

        [self log:@"正在写入…"];
        if (![self copyFrom:src to:tgt]) {
            [self log:@"✗ 写入失败，尝试恢复"];
            [fm removeItemAtPath:tgt error:nil];
            [fm copyItemAtPath:bak toPath:tgt error:nil];
            [self setBusy:NO];
            return;
        }
        [self log:@"✓ 写入完成"];

        chmod([tgt fileSystemRepresentation], 0644);

        [self log:@"正在校验…"];
        NSString *dstMd5 = [self md5Of:tgt progress:nil];
        [self log:@"目标 md5: %@", dstMd5];
        if ([srcMd5 isEqualToString:dstMd5]) {
            [self log:@"✓✓ 校验通过"];
            [self log:@"回滚: cp -f %@ %@", bak, tgt];
        } else {
            [self log:@"✗ md5 不一致，自动回滚"];
            [fm removeItemAtPath:tgt error:nil];
            [fm copyItemAtPath:bak toPath:tgt error:nil];
        }
        [self setBusy:NO];
    });
}

#pragma mark - 回滚

- (void)doRollback {
    [self setBusy:YES];
    [self log:@"===== 回滚 ====="];
    NSString *dir = self.paksDir;
    NSString *name = self.selectedTarget;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *e = nil;
        if (!SEGrantPath(dir, &e)) { [self log:@"✗ 扩展失败：%@", e]; [self setBusy:NO]; return; }
        NSArray *items = [fm contentsOfDirectoryAtPath:dir error:nil];
        NSMutableArray *baks = [NSMutableArray array];
        for (NSString *f in items) {
            if ([f hasPrefix:[name stringByAppendingString:@".bak_"]]) [baks addObject:f];
        }
        if (!baks.count) { [self log:@"✗ 没有备份"]; [self setBusy:NO]; return; }
        NSString *last = [[baks sortedArrayUsingSelector:@selector(compare:)] lastObject];
        [self log:@"使用备份: %@", last];
        NSString *tgt = [dir stringByAppendingPathComponent:name];
        NSString *bak = [dir stringByAppendingPathComponent:last];
        [fm removeItemAtPath:tgt error:nil];
        if ([fm copyItemAtPath:bak toPath:tgt error:nil]) {
            chmod([tgt fileSystemRepresentation], 0644);
            [self log:@"✓ 已回滚"];
        } else {
            [self log:@"✗ 回滚失败"];
        }
        [self setBusy:NO];
    });
}

#pragma mark - UITextField

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    [self log:@"路径已更新: %@", tf.text];
    return YES;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return MAX(self.gamePaks.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    if (self.gamePaks.count == 0) {
        c.textLabel.text = @"(检测后这里列出游戏里的 pak)";
        c.textLabel.font = [UIFont systemFontOfSize:11];
        c.accessoryType = UITableViewCellAccessoryNone;
    } else {
        NSString *n = self.gamePaks[ip.row];
        c.textLabel.text = n;
        c.textLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
        c.accessoryType = [n isEqualToString:self.selectedTarget] ? UITableViewCellAccessoryCheckmark
                                                                  : UITableViewCellAccessoryNone;
    }
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (self.gamePaks.count == 0) return;
    self.selectedTarget = self.gamePaks[ip.row];
    [tv reloadData];
    [self refreshStatus];
    [self log:@"已选目标: %@", self.selectedTarget];
}

@end
