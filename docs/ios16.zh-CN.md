# iOS 16 移植版

`ios16` 分支把 Kettu 的最低系统从 iOS 18 降到 iOS 16.4，目标是装了 TrollStore 的 iOS 16.6.1 设备。本文说明怎么安装、和官方版差在哪、移植是怎么做的，以及怎么同步官方的新版本。命令都在仓库根目录运行。

## 安装

需要一台已装好 TrollStore 的设备。TrollStore 不支持所有系统版本，支持范围见[它的说明](https://github.com/opa334/TrollStore#readme)。

1. 登录 GitHub，打开 [iOS 16 IPA 的构建列表](https://github.com/zcp1997/ios/actions/workflows/ios16-ipa.yml)，点进最近一次“Build IPA”成功的构建。只跑模拟器检查的构建没有 IPA。
2. 在页面底部的 Artifacts 下载 `Kettu-iOS16`，约保留 90 天。解压得到 `Kettu-<版本>-ios16-<提交>.ipa`。
3. 把 IPA 传到手机，用 TrollStore 打开并安装。
4. 在电脑端打开 **设置 › 远程访问 › 添加设备**，用 App 扫码配对。

也可以用命令下载：

```sh
gh run download <构建编号> -R zcp1997/ios -n Kettu-iOS16
```

更新时直接覆盖安装这里构建的新 IPA，不要先删旧版，通常可以保留配对和设置。这一点还没在真机上验证，第一次更新前请确保能重新配对。

闪退日志在手机的 **设置 › 隐私与安全性 › 分析与改进 › 分析数据** 里，文件名以 `Kettu` 开头。

## 和官方版的差别

去掉的：

- 主屏幕和锁屏小组件、灵动岛、实时活动。
- 系统推送。推送要用苹果开发者账号签名，TrollStore 的包没有这个权限，所以 App 在后台或关闭时不会提醒。打开 App 后，待处理的请求照常显示在标签栏上方。
- 点 `https://kettu.sh/pair#…` 链接直接跳进 App。它会在 Safari 里打开，请改用扫码，或者把链接粘贴到 App 的配对页。

简化的：

- “新建会话”是普通标签，不是单独的圆形按钮。
- 已发送消息里的提及和链接只有图标和颜色，没有底框。
- 长按回复里的链接没有菜单，点按正常。
- Siri 结果卡片里的按钮点了没反应。
- 部分动画和滚动位置与 iOS 18 略有出入。

## 验证到什么程度

每次构建会跑核心测试，并在 iOS 16.4 模拟器上用演示数据打开 30 个界面，再用链接打开用量页、收件箱和配对页。脚本只能发现闪退和打不开，界面对不对要看截图。

CI 用的 Intel 机器没有对应的点对点连接库（libdatachannel），所以测试和模拟器都不含这部分，IPA 里是完整的。

配对、连接电脑、查看和发送消息已在 iOS 16.6.1 的真机上试过。下面这些还没有验证过，建议在真机上试：登录 Kettu 账户、语音、远程桌面、终端、从其他 App 分享，以及设置类页面的左滑按钮。

官方版自带、这里没有改的两个问题：

- 在“更新”页左滑“跳过”，如果请求失败，原来的排队状态可能丢失。
- 电脑离线时，Bot 频道里的仓库仍能左滑删除，操作可能失败。

## 移植是怎么做的

**数据刷新。** 官方代码用的 Observation 要 iOS 17，这里换成 [swift-perception](https://github.com/pointfreeco/swift-perception)：`@Observable` 变成 `@Perceptible`，`@Bindable` 变成 `@Perception.Bindable`，读取数据的界面代码包在 `WithPerceptionTracking` 里。漏包的地方不会报错，但数据变了界面可能不刷新。这些改写由 `tools/ios16/port.py` 自动完成，重复运行不会再改动。

**缺少的系统接口。** `Kettu/iOS16/` 用相同的名字补上 iOS 17、18 才有的 SwiftUI 接口，官方代码因此大多不用改。`Packages/KettuKit/Sources/KettuKit/` 里的 `Mutex.swift` 和 `Perception.swift` 作用相同。

**键盘留白。** 会话、Bot 等带输入框的页面自己给键盘留位置，再用 `.ignoresSafeArea(.keyboard, edges: .bottom)` 避开系统的那一份。iOS 16 仍按键盘剩下的高度量这个页面，输入框加键盘占位放不下时，整页会上移，输入框和键盘之间也会空出一截。所以这一行前面要加 `.fitsOverKeyboard()`（在 `Kettu/iOS16/KeyboardGuide.swift`）。

**图片缩放。** 官方代码把缩小解码的图片设成小于 1 的 `scale`，让它保留原图的尺寸。真机的崩溃报告显示，iOS 16 在 CoreUI 登记图片时抛出异常；在 macOS 上直接调用同一个方法，`scale` 小于 1 会报 `scale must be > 0`，所以这很可能就是原因。`Kettu/Media/MediaItem.swift` 里改成了 1，需要按原图大小显示的地方改用另外保存的原图尺寸。合并官方代码时，留意新增的 `UIImage(cgImage:scale:orientation:)`，`scale` 不要小于 1。

**工程设置。** 改动在 `Kettu.xcodeproj/project.pbxproj` 和 `Packages/KettuKit/Package.swift`：

- 最低系统从 18.0 改为 16.4。
- App 不再依赖、也不再嵌入 `KettuWidgets`；`Kettu/Info.plist` 去掉了 `NSSupportsLiveActivities`。
- iOS 16 读不了 `AppShortcuts.xcstrings`，改用 `port.py` 从它生成的 `AppShortcuts.strings`。原文件必须留在 `Kettu` target 的排除列表（`membershipExceptions`）里，否则编译会失败。
- `iOS16/Views.swift` 同时属于分享扩展 `KettuShare`。
- Release 按单个文件编译（`SWIFT_COMPILATION_MODE = singlefile`）。
- `KettuKit` 依赖 swift-perception，`KettuHighlight` 依赖 `KettuKit`。swift-perception 固定在 2.0.11，因为 2.0.12 起要 Xcode 27，而 CI 用的是 Xcode 26.6。

**编译器问题。** Xcode 26.6 的 Swift 6.3 有个[已知问题](https://github.com/swiftlang/swift/issues/94708)：优化编译时，`withTaskGroup` 的子任务如果从 `do` 和 `catch` 里分别返回元组，结果可能丢失，严重时会闪退。曾经因此打不开会话详情，而模拟器用的 Debug 版本没有这个问题。现在 CI 编译 IPA 时用 `KEEP_RESULTS` 里的参数限制 LLVM 的死存储消除，避开这个错误，并先用 `tools/ios16/groups.swift` 检查参数是否有效。会话请求和另外 3 处类似的代码也改成了只在一处返回。

**打包。** `tools/ios16/pack.sh` 给 App 做临时签名（ad-hoc）并写入权限，不需要苹果账号，然后检查最低系统、签名和链接的系统库，有问题就让构建失败。脚本里的前缀 `KETTU00016` 不要改：配对信息按它存在钥匙串里，改了就要重新配对。

## 构建

推送到 `ios16` 分支会自动构建，不需要本机有 Xcode。只改 `.md` 文件，或提交信息带 `[skip ci]`，不会触发。

| 任务 | 内容 | 产物 | 上次用时 |
| --- | --- | --- | --- |
| Build IPA | 编译 Release 并打包 | `Kettu-iOS16`、`build-log` | 约 1 小时 10 分 |
| Core tests | KettuKit 的测试 | 无 | 约 20 分钟 |
| Open on iOS 16 | 编译 Debug，在模拟器上逐个打开界面 | `screens`、`smoke-log` | 约 1 小时 15 分 |

IPA 还没编完时再次推送，会取消正在编的那次，所以改动最好攒成一批再推。

这个 workflow 不在默认分支上，网页上没有“Run workflow”按钮，手动运行要用命令：

```sh
# 重新构建全部
gh workflow run ios16-ipa.yml -R zcp1997/ios --ref ios16

# 不编译 App，只用上次的模拟器版本重新检查界面，并找出可能漏包 WithPerceptionTracking 的地方
gh workflow run ios16-ipa.yml -R zcp1997/ios --ref ios16 -f open_last_build=true
```

第二条依赖 GitHub 缓存里上次的模拟器版本，缓存被清掉就会失败，这时要先完整构建一次。

## 同步官方新版本

第一次先添加官方仓库：

```sh
git remote add upstream https://github.com/KettuAI/ios.git
```

任何一步出错都先停下来解决，不要继续提交和推送。想放弃这次合并，在提交前运行 `git merge --abort`。

1. 确认本地没有未提交的内容，再切到最新的 `ios16`：

   ```sh
   git status --short
   git switch ios16
   git pull --ff-only origin ios16
   git log --oneline origin/ios16..ios16
   ```

   第一条和最后一条都应该没有输出。否则先把自己的改动另外存好，不然会随合并一起推到公开仓库。

2. 合并官方代码，先不提交：

   ```sh
   git fetch upstream
   git merge --no-ff --no-commit upstream/main
   ```

   有冲突就逐个解决。下面的命令显示移植版在某个文件里改过什么：

   ```sh
   git diff $(git merge-base HEAD upstream/main) HEAD -- <文件>
   ```

   `project.pbxproj`、`Info.plist` 或 `Package.swift` 冲突时，保留上面“工程设置”里的各项。`Kettu.xcodeproj` 里的 `Package.resolved` 冲突时，swift-perception 仍应是 2.0.11。

3. 改写新代码：

   ```sh
   python3 -B tools/ios16/port.py
   ```

   标着 `by hand` 的行是脚本处理不了的，要自己看是否需要包上 `WithPerceptionTracking`。目前固定有 3 条，不用管：`Controls.swift` 和 `SwarmMarks.swift` 的 `AsyncImage placeholder`，`ReplyBlocks.swift` 的 `.fullScreenCover $0`。

4. 找出新代码里要手动改的表单写法：

   ```sh
   git diff HEAD -- '*.swift' | grep -E '^\+.*\.(swipeActions|listRow[A-Za-z]+)\('
   ```

   没有输出就不用改。iOS 16 的表单行会丢掉这些设置，只有表单（`Form`）里的行要换，普通列表不用：

   | 官方写法 | 换成 |
   | --- | --- |
   | `.swipeActions` | `.formSwipeActions` |
   | `.listRowInsets` | `.formRowInsets` |
   | `.listRowBackground` | `.formRowFill`，只接受颜色，其他背景要另外处理 |
   | `.listRowSeparator(.hidden, edges: .bottom)` | `.containerValue(\.formUndivided, true)` |

   另外，`Section` 在这里默认指表单的分组。菜单里的由脚本改成 `SwiftUI.Section`，普通列表里的要手动改。整个文件都不含表单时，也可以把它加进 `port.py` 的 `SYSTEM_SECTIONS`，再运行一次脚本。

   再确认自己给键盘留位置的页面都加了 `.fitsOverKeyboard()`，没有输出就是都加了：

   ```sh
   grep -rl 'KeyboardInsetAnchor(observer' Kettu | xargs grep -L 'fitsOverKeyboard()'
   ```

5. 全部改完后再暂存，然后检查。都不需要 Xcode：

   ```sh
   git add -A
   git status --short
   python3 -B tools/ios16/port.py --check
   git diff --cached --check HEAD
   git diff --cached --name-only -z --diff-filter=d HEAD -- '*.swift' |
     xargs -0 -n 1 swiftc -frontend -parse
   ```

   看一遍 `git status` 列出的文件，确认都属于这次合并。后面的检查如果让你又改了文件，要从 `git add -A` 重新来，否则提交的还是改之前的内容。

   最后一条只查语法，没有输出就是通过，需要命令行工具（`xcode-select --install`）。类型错误和缺少的接口要等 CI 编译才知道。

6. 提交并推送，构建会自动开始：

   ```sh
   git commit -m "chore: merge upstream into ios16"
   git push origin ios16
   ```

7. 构建结束后看 `screens` 里的截图，确认界面正常，再装到手机上。

### 构建失败时

编译失败先看 `build-log` 或 `smoke-log` 里的 `errors.txt`，它从日志里挑出了错误；没有内容时看同一个包里的 `build.log`。打包失败看 `Pack the IPA` 这一步的日志。常见的有：

- **`is only available in iOS 17.0 or newer`**：官方用了新接口。在 `Kettu/iOS16/` 里补一个同名的，或在调用处用 `if #available` 分开写。
- **找不到类型或方法**：可能是官方开始用 Xcode 27 才有的接口。Xcode 26.6 不认识这个名字，加 `if #available` 没用，要补一个同名实现、换成别的接口，或用条件编译去掉。
- **编译器自己崩溃**：Swift 6.3 有两种已知情况。带泛型的 `@MainActor` 类要写上 `nonisolated deinit {}`；`Binding(get:set:)` 要传闭包，不能直接传函数名。
- **`Check that task groups keep their results` 失败**：换了 Xcode 后，`KEEP_RESULTS` 里的参数可能不再有效，见上面的“编译器问题”。不要跳过这项检查。
- **`the widgets are in the app`**（打包时）：合并时把小组件带回来了。在 `project.pbxproj` 里，从 App 的 `Embed Foundation Extensions` 和 `dependencies` 中去掉 `KettuWidgets`。

如果能编过，但某个界面数据变了却不刷新，用上面的 `open_last_build` 再跑一次，结果在 `screens` 的 `reads.txt` 里。那里列出的是可能有问题的位置，有些只是 `Binding` 的重复读取，要结合界面是否真的不刷新来判断。
