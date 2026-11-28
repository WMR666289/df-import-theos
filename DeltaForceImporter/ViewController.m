#import "ViewController.h"

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"三角洲导入器";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    CGFloat W = self.view.bounds.size.width;
    CGFloat y = 100;

    // 状态标签
    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, y, W-32, 44)];
    self.statusLabel.numberOfLines = 2;
    self.statusLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.statusLabel.text = @"游戏：未检测  pak：未选";
    [self.view addSubview:self.statusLabel];
    y += 52;

    // 三个按钮
    NSArray *titles = @[@"① 获取权限 + 检测游戏", @"② 选择 pak", @"③ 一键导入"];
    NSArray *sels = @[@"onDetect", @"onPick", @"onImport"];
    for (int i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(16, y, W-32, 44);
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.backgroundColor = [UIColor systemBlueColor];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.layer.cornerRadius = 8;
        b.tag = i;
        [b addTarget:self action:NSSelectorFromString(sels[i]) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:b];
        if (i == 0) self.btnDetect = b;
        if (i == 1) self.btnPick = b;
        if (i == 2) { self.btnImport = b; }
        y += 52;
    }
    self.btnPick.enabled = YES;
    self.btnImport.enabled = NO;

    // 日志
    CGFloat logH = self.view.bounds.size.height - y - 40;
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(16, y, W-32, logH)];
    self.logView.editable = NO;
    self.logView.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.logView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.logView.layer.cornerRadius = 8;
    self.logView.text = @"(就绪)\n";
    [self.view addSubview:self.logView];
}

- (void)log:(NSString *)s {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.logView.text = [self.logView.text stringByAppendingFormat:@"%@\n", s];
        NSRange r = NSMakeRange(self.logView.text.length, 0);
        [self.logView scrollRangeToVisible:r];
    });
}

- (void)updateStatus {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *g = self.paksDir.length ? @"✓ 已找到" : @"未检测";
        NSString *p = self.pakPath.length ? [self.pakPath lastPathComponent] : @"未选";
        self.statusLabel.text = [NSString stringWithFormat:@"游戏：%@   pak：%@", g, p];
        self.btnImport.enabled = (self.paksDir.length && self.pakPath.length);
    });
}

// ① 检测
- (void)onDetect {
    [self log:@"-- 获取沙盒权限 --"];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSString *e = nil;
        if (!SEInit(&e)) {
            [self log:[NSString stringWithFormat:@"✗ exploit 初始化失败：%@", e ?: @"未知"]];
            return;
        }
        [self log:@"✓ exploit 符号已加载"];

        NSString *e2 = nil;
        if (SEGrantPath(@"/private/var/containers/Bundle/Application", &e2)) {
            [self log:@"✓ 已获得 Bundle 目录访问权"];
        } else {
            [self log:[NSString stringWithFormat:@"⚠ Bundle 扩展失败：%@", e2 ?: @"未知"]];
        }

        NSString *e3 = nil;
        NSString *d = SEResolvePaksDir(&e3);
        if (d) {
            self.paksDir = d;
            [self log:[NSString stringWithFormat:@"✓ 找到：%@", d]];
            NSString *e4 = nil;
            if (SEGrantPath(d, &e4)) [self log:@"✓ 已获得 paks 目录访问权"];
            else [self log:[NSString stringWithFormat:@"⚠ paks 扩展失败：%@", e4 ?: @"未知"]];
        } else {
            [self log:[NSString stringWithFormat:@"✗ 未找到游戏：%@", e3 ?: @"未知"]];
        }
        [self updateStatus];
    });
}

// ② 选 pak
- (void)onPick {
    UIDocumentPickerViewController *p;
    if (@available(iOS 14.0, *)) {
        p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeData] asCopy:YES];
    } else {
        p = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    }
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    NSString *dst = [@"/var/mobile" stringByAppendingPathComponent:
                     [@"DFImport_" stringByAppendingString:u.lastPathComponent]];
    [[NSFileManager defaultManager] removeItemAtPath:dst error:nil];
    NSError *e = nil;
    if ([[NSFileManager defaultManager] copyItemAtPath:u.path toPath:dst error:&e]) {
        self.pakPath = dst;
        [self log:[NSString stringWithFormat:@"✓ 已加载 %@", u.lastPathComponent]];
    } else {
        [self log:[NSString stringWithFormat:@"✗ 复制失败：%@", e.localizedDescription]];
    }
    [self updateStatus];
}

// md5
static NSString *MD5OfFile(NSString *p) {
    NSData *d = [NSData dataWithContentsOfFile:p];
    if (!d) return nil;
    unsigned char r[CC_MD5_DIGEST_LENGTH];
    CC_MD5(d.bytes, (CC_LONG)d.length, r);
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [s appendFormat:@"%02x", r[i]];
    return s;
}

// ③ 导入
- (void)onImport {
    [self log:@"-- 开始导入 --"];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *tgt = [self.paksDir stringByAppendingPathComponent:@"pak-0-1-pakchunk31-iosclient.pak"];

        NSString *srcMd5 = MD5OfFile(self.pakPath);
        if (!srcMd5) { [self log:@"✗ 读不到源 pak"]; return; }
        [self log:[NSString stringWithFormat:@"源 md5：%@", srcMd5]];

        NSString *e = nil;
        if (SEGrantPath([tgt stringByDeletingLastPathComponent], &e)) {
            [self log:@"✓ 目标目录扩展成功"];
        } else {
            [self log:[NSString stringWithFormat:@"⚠ 目标目录扩展失败：%@", e ?: @"未知"]];
        }

        // 备份
        NSTimeInterval ts = [[NSDate date] timeIntervalSince1970];
        NSString *bak = [tgt stringByAppendingFormat:@".bak_%d", (int)ts];
        if ([fm fileExistsAtPath:tgt]) {
            [fm removeItemAtPath:bak error:nil];
            if ([fm copyItemAtPath:tgt toPath:bak error:nil]) [self log:@"✓ 已备份"];
            else [self log:@"⚠ 备份失败（继续）"];
        }

        // 替换
        [fm removeItemAtPath:tgt error:nil];
        NSError *e2 = nil;
        if (![fm copyItemAtPath:self.pakPath toPath:tgt error:&e2]) {
            [self log:[NSString stringWithFormat:@"✗ 写入失败：%@", e2.localizedDescription]];
            return;
        }
        [self log:@"✓ 已写入"];

        chmod([tgt fileSystemRepresentation], 0644);
        [self log:@"✓ chmod 644"];

        NSString *dstMd5 = MD5OfFile(tgt);
        [self log:[NSString stringWithFormat:@"设备 md5：%@", dstMd5]];
        [self log:[srcMd5 isEqualToString:dstMd5] ? @"✓✓ 验证通过，导入完成" : @"✗ md5 不匹配"];
    });
}

@end
