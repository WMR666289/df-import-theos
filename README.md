# 三角洲 iOS 导入器（Theos / Ubuntu 编译版）

**不用绑卡、不用 macOS、不用越狱。** 用 GitHub Actions 的 **ubuntu** runner + Theos 交叉编译出 IPA。

## 为什么改成 ObjC + Theos

| 方案 | macOS runner | 结果 |
|---|---|---|
| 原 Swift + Xcode | 需要 | ❌ 免费账号不支持（需绑卡） |
| **ObjC + Theos** | **ubuntu 就行** | ✅ 完全免费 |

## 功能（3 个按钮）

```
① 获取权限 + 检测游戏
② 选择 pak
③ 一键导入（备份 + 替换 + chmod 644 + md5 验证）
```

## 技术栈

```
语言:    Objective-C（非 Swift，为了 Theos 能编译）
UI:      UIKit（代码布局，无 storyboard）
编译:    Theos（application target）
签名:    ldid + entitlements（含 no-sandbox + App Group）
CI:      GitHub Actions ubuntu-latest
```

## 文件结构

```
Makefile                               Theos 构建配置
.github/workflows/build.yml            ubuntu + Theos 编译流程
DeltaForceImporter/
  main.m                               UIApplicationMain
  AppDelegate.h/.m                     窗口
  ViewController.h/.m                  UI + 导入逻辑
  SandboxEscape.h/.m                   ★ exploit（container_query_*）
  Info.plist                           含 AppGroups
  DeltaForceImporter.entitlements      no-sandbox + App Group
```

## Theos 访问权限说明

Theos 编译的应用如果在**未签名**状态下（`ldid -S` 伪签名）安装：
- `platform-application` + `no-sandbox` entitlements 会被写入二进制
- 但**App Group 必须由真实签名（AltStore/SideStore/Sideloadly）提供**

**所以安装时仍需用 AltStore/SideStore/Sideloadly 签名（带 App Groups）**，Theos 只是替代了"编译"这一步。

## 编译（GitHub Actions，ubuntu）

```
1. 推送到 GitHub（仓库已改成 public，ubuntu runner 免费）
2. Actions 自动跑
3. 约 5~8 分钟（Theos 首次要下 SDK）
4. Artifacts → DeltaForceImporter-ipa
```

## 已知风险

1. **Theos 在 ubuntu 上编译 arm64 iOS app** 需要在 workflow 里正确设置 SDK（已处理）
2. **ldid 编译**：Procursus 的 ldid 需要 `libplist`，workflow 里已装依赖，但可能仍需调整
3. **Swift 已全部改成 ObjC**，避免 Swift toolchain 问题
4. `THEOS_PACKAGE_SCHEME = rootless` 只为产出 .app，不关心 deb 安装路径

## 如果 Theos 编译失败

workflow 会产出 `build-log`，把日志发我，我改 Makefile / 源码。

## 上游致谢

- [forcequitOS/worse_query](https://github.com/forcequitOS/worse_query) — 沙箱逃逸 PoC
- [theos/theos](https://github.com/theos/theos) — iOS 构建工具链
- [theos/sdks](https://github.com/theos/sdks) — iOS SDK
