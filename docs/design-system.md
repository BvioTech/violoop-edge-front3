# 设计系统（向 edge-front2 对齐）

> 2026-12-02 起，设计基准从“无设计稿、业务逻辑对齐即可”改成 **edge-front2
> 的既有设计**：颜色、字体、间距、圆角、发光和共享组件以
> `../edge-front2/lib/theme/` 与 `../edge-front2/lib/shared/widgets/` 为准。
> 本文记录这一次落地的范围、token 与组件的对应关系，以及还没有对齐的部分。

## 本轮范围

用户确认的分阶段范围：

1. **本轮**：设计 token + 共享组件 + 壳层/头部接入（本文）。
2. **下一阶段**：首页按 edge-front2 布局重排——轮播图、建议/日程任务卡、
   左右滑进 plan/calendar、3D 吉祥物放进右上角机器人位（220 × 220）。
3. **再往后**：其余业务页（plan、calendar、commitment、voice、通知层等）
   补齐与改造。

首页重排没有放进本轮，是因为它依赖 front3 还不存在的 HomeStore
（`/agenda/list`、`/suggestion/list`）、PlanStore 和 plan/calendar 目标页；
只把壳搭出来会得到一套点不动的轮播和滑动入口。

## Token：`qml/DesignTokens.qml`

一个普通的 QML `QtObject`，由 `main.cpp` 在 QML 引擎启动前创建一次，并以
**`theme` context property** 注入。页面只写 `theme.colors.*`、
`theme.type.*`、`theme.spacing.*`、`theme.radii.*`，不再写死十六进制色值
或字号。

> **为什么不是 QML 单例**：最初用了 `pragma Singleton` + `QT_QML_SINGLETON_TYPE`。
> 桌面/离屏（解释执行）一切正常，但部署到 dev1 后整个 header 消失——真机上
> qmlcachegen 的 AOT 编译把**同模块**的单例解析成了类型壳，所有 token 读取
> 都是 `undefined`，而构建期、qmlcachegen、`qmllint` 都不报错。`import
> EdgeFrontQt` 显式导入在解释执行下能救回来，但在全量 AOT 构建里仍然复现
> （`build/` 增量构建恰好走了旧缓存，才让离屏测试误判为通过）。
> context property 在运行时解析，和 `nav`/`statusStore` 是同一条已经被真机
> 验证过的路径，不依赖 AOT 对单例的特殊处理。

### 颜色（`theme.colors`）

逐项取自 `edge-front2/lib/theme/app_colors.dart`：

| token | 值 | 用途 |
| --- | --- | --- |
| `background` | `#010301` | 页面底色 |
| `card` | `#10191B` | 卡片/浮层 |
| `surfaceTag` | `#0D3547` | 任务卡角标 |
| `border` / `borderStrong` | `#1F2937` / `#374151` | 常规边框 |
| `borderFaint` / `borderSubtle` / `borderCard` | `#14FFFFFF` / `#21FFFFFF` / `#33CFCFCF` | 设备胶囊 / 轮播 / 任务卡 |
| `text` / `textMuted` | `#FFFFFF` / `#99FFFFFF` | 主/次文字 |
| `accent` / `accentDim` | `#009EB7` / `#8A009EB7` | 品牌青 |
| `attention` | `#B75A3B` | 失败/需审批 |
| `ok` / `err` / `neutral` | `#10B981` / `attention` / `#6B7280` | 语义状态 |
| `warning` / `warningText` / `warningStrong` | `#F5A623` / `#FDE68A` / `#FF9800` | 弱连接、≥300ms、≥1000ms |
| `pillNeutral` / `pillScrim` | `#2E2E2E` / `#57000000` | 日期胶囊 |
| `glowTabSurface` / `accentHairline` | `#AA122229` / `#5A009EB7` | GlowTab |
| `devicePillTop` / `devicePillBottom` | `#4D1A1A1A` / `#660D0D0D` | 设备胶囊渐变 |
| `arcGlowBackground` | `#05090B` | 语音页背景 |

日历/事件色、通知层提示色也一并保留（`eventGreen/Blue/Purple/Red`、
`promptInfo/Approve/Badge`、`calendarAxis`），供下一阶段直接使用。

### 字阶（`theme.type`）

来自 `edge-front2/lib/theme/app_theme.dart` 的 textTheme，按设计像素
书写（面板逻辑宽度 1240）：

| token | 字号/字重 | 用途 |
| --- | --- | --- |
| `displayLarge` | 160 / 700 / ls 2 | 首页大时钟 |
| `clockSeconds` / `clockPeriod` | 80 / 400、32 / 400 | 秒、AM/PM |
| `headlineLarge` | 40 / 800 | 已排期任务卡标题 |
| `headlineMedium` | 36 / 700 | 建议卡标题 |
| `headlineSmall` | 32 / 700 | 角标、语音 CTA |
| `titleLarge` | 28 / 500 / ls 1 | 设备胶囊 |
| `labelLarge` | 24 / 600 / ls 1 | 按钮、动作标签 |
| `bodyLarge` | 24 / 400 | 日期胶囊 |
| `bodyMedium` / `bodySmall` | 18 / 400、16 / 400 | 正文、次要文字 |
| `labelMedium` | 14 / 500 | 标签 |
| `titleMedium` / `displaySmall` | 18 / 600、40 / 600 | 调试/测试页 |
| `glowTabLabel` | 32 / 900 / ls 0.64 | GlowTab |
| `mono` / `monoSmall` | 16 / 13，DejaVu Sans Mono | 等宽数据 |

开发页（工厂测试/调试/版本升级）按 front2 `DevScaffold` 的 **2× 文字缩放**
使用单独的档位：`devTitle` 80/600、`devBody` 36/400、`devCaption` 36/600、
`devBodySmall` 32/400、`devLabel` 48/600；`DevButton`/`NavCard`/`StatusPill`
用的就是这些。

字体族与 fallback 也照搬 front2：`Noto Sans CJK SC` → `DejaVu Sans` →
`Noto Sans Kannada` → `Noto Color Emoji`。`main.cpp` 在 `QGuiApplication`
之后用 `QFont::setFamilies()` 设同一串；`theme.fontFamily` 只给显式需要
字体的组件用。

### 间距 / 圆角（`theme.spacing`、`theme.radii`）

`xs 4 / sm 8 / md 16 / lg 24 / xl 32 / xxl 64`，以及壳层常量：
`headerHeight 112`、`headerHorizontal 40`、`headerTop 24`、
`headerBottom 20`、`statusIconGap 44`、`screenHorizontal 32`、
`screenTop 32`。

圆角：`button 12`、`card 16`、`taskCard 20`、`carousel 42`、
`devicePill 26`、`glowTab 26`、`datePill 34`、`cornerTag 20`、
`pill 999`。

## 共享组件（`qml/`，保持 flat 结构）

| 组件 | 对应 front2 | 说明 |
| --- | --- | --- |
| `AppHeader.qml` | `AppStatusHeader` / `_StatusIcons` | 112px 头部；左侧 WiFi/云/HDMI（含次输入）/USB/配对口，右侧设备胶囊；颜色规则逐条对齐（弱 WiFi 琥珀、延迟 ≥300/≥1000ms 分级） |
| `StatusGlyph.qml` | Material Icons（Flutter 字体） | Qt 没有 Material Icons，改用 Canvas 画 WiFi 四格、云、HDMI、USB、cable、USB-C 六个字形，尺寸/描边按 34/36px 对齐 |
| `DevicePill.qml` | `_DevicePill` | 渐变 + `borderFaint` + 青色圆点 + `titleLarge`；`interactive` 时显示 chevron |
| `PillButton.qml` | `FilledPillButton` / `OutlinedPillButton` | 2px 描边、12px 圆角、24/16 内边距、`labelLarge` |
| `GlowTab.qml` | `GlowTab` | 574×88、26px 圆角、底部径向青光、busy 旋转弧 |
| `CornerTag.qml` | `_CornerTag` | 78px 高，仅右上/左下圆角 |
| `DatePill.qml` | `_DatePill` | 67px 高、全圆角、日历字形 + `bodyLarge` |
| `TaskCard.qml` | `_TaskCard` | 1132×239 比例、圆角 20、角标/标题/日期/动作四件套 |
| `HiddenTapTarget.qml` | `_DevTapTarget` | 1.5s 内 5 连击触发一次，超时清零 |
| `ArcGlowBackdrop.qml` | `ArcGlowBackdrop` | 两段贝塞尔光刃，Canvas 径向渐变模拟模糊 |
| `DevPage.qml` | `DevScaffold` | 开发页壳层：2× 返回按钮、80px 标题、右侧动作区、可选的通过/不通过/待测 pill |
| `DevButton.qml` | `OutlinedPillButton` / `FilledPillButton`（2×） | `PillButton` 的 2× 版本（48px 标签、48/32 内边距） |
| `DevSlider.qml` | — | 开发页滑块，tokens 着色（调试页音量、背光测试） |
| `NavCard.qml` | `_LauncherCard` / `_NavCard` | 标题 + 描述 + 状态点 + chevron 的入口卡 |
| `StatusPill.qml` | `_StatusPill` | 通过/不通过/待测的 verdict 胶囊 |
| `StatusDot.qml`（改造） | `StatusDotIndicator` | 颜色改读 `theme.colors` |
| `ActionCard.qml`（改造） | `StatusTile` 的卡片观感 | 颜色/圆角/标题字阶改读 token |
| `DevDesignPage.qml` | — | 仅供真机/离屏截图核对 token 与组件的开发页，从开发菜单进入 |

头部之外，`AppShell.qml` 的窗口底色改成 `theme.colors.background`，
原来 64px 的深色状态条换成 112px 的 `AppHeader`（与页面同底色，不再是一
条独立横条）；`StatusHeader.qml` 已删除。

## 全局弹窗（prompt 层）

front2 的 `NotificationDrawer` + `GlobalPromptDrawer` + `NotificationLayer`
一整套，落成下面的文件：

| 文件 | 作用 |
| --- | --- |
| `qml/PromptLayer.qml` | 挂在 `AppShell.rotatedRoot` 里的一层（z 900）：共享遮罩 + 三个槽的抽屉（ambient / keygen / authorization） |
| `qml/PromptDrawer.qml` | 抽屉本体：340ms 下滑入场、teal/amber 两套渐变、hero 图、标题、内容槽、底部按钮、吉祥物探头 |
| `qml/PromptAttachments.qml` + `PromptAttachmentCard.qml` | 单文件一张卡；多文件折叠成“叠卡”，点一下展开/收起 |
| `qml/PromptSummaryPill.qml` | 标题下的一行摘要胶囊（mail / eye / shield / touch / info 字形） |
| `qml/PromptActionButton.qml` | 底部 action（Figma 的 “Little Tab”）：主按钮带 accent 底光，次按钮描边 |
| `qml/PromptGlyph.qml` | Canvas 画的小图标（image / mail / eye / shield / touch / info / check） |
| `qml/PromptPreviewPage.qml` | 开发菜单 →“全局弹窗”预览页 |
| `src/PromptStore.{h,cpp}` | 把设备事件翻译成上面这些 QML 能直接绑定的 prompt map |

数据形状（`PromptStore.h` 顶部有完整说明）：`tone`、`title`、`body`、
`summary`、`attachments`、`actions`、`timeoutSec`、`dismissible`、
`mascot`、`countdownTo`。`ambient` 一次一个（toast / 恢复出厂回执 / 预览），
`keygen` 和 `authorization` 各自单槽、绝不自动消失——按键提示是物理按键
解决的，授权提示的“同意”也只能按设备按钮，kiosk 只提供 `拒绝`
（`POST /sign/authorize-reject`）。

事件接线（一切都在 `main.cpp`，`PromptStore` 自己不碰网络，和
`MascotInputs` 一样可单测）：

- `notification`（`kind: generic/keygen/authorization`）→ toast、
  按键提示、授权提示；`durationSec` 到点由 store 里的 `QTimer` 关掉。
- `factory-reset:result` → 恢复出厂回执（armed / failed / unconfirmed）。
- 重连时清掉过期的授权槽并拉一次 `/sign/authorize-status`；快照与事件
  竞争时以事件为准（记录请求时的序号，晚到的旧快照不采纳）。

### 真机上踩到的两个 AOT 差异

- **标题渐变**：Figma 的标题左右渐隐用 `MultiEffect` + 渐变遮罩实现，桌面
  / 离屏正常，真机（qmlcachegen）上标题整体不可见（和当年 QML 单例那次
  同类）。现在标题直接画白色；front2 对带 emoji 的标题同样放弃渐隐。
- **抽屉高度**：`chrome.height` 起初绑 `contentColumn.height`，真机上
  摘要胶囊 / 正文比第一帧晚一拍落位，抽屉背景就停在它们上面，页面从
  缝里透出来。改成读 `childrenRect.height`（子项实际几何）后正常；
  早先试的 `implicitHeight` 也会滞后。`durationSec` 自动关闭也从 QML
  `Timer` 挪进了 `PromptStore` 的 `QTimer`，不依赖 QML 那侧的定时器。

### 素材

`assets/prompt/notif_hero.png`、`notif_approve_hero.png`、`robot.png`
都是 front2 的专有设计素材：和轮播图一样不进 GPL 二进制，随包安装到
`/opt/violoop-edge-kiosk-qt/assets/prompt/`，由 `main.cpp` 以文件 URL
交给 QML（见 `assets/prompt/LICENSES.md` 和 `packaging/debian/copyright`）。

### 验证

`ctest` 新增 `prompt_store`（事件解析、toast 超时、keygen 解析后停留、
授权拒绝与重连快照）。真机上用 `EDGE_KIOSK_PREVIEW_PROMPT=...` 或
`POST /notify` 触发后 `SIGUSR1` 截图；toast 6 秒后自动消失、审批弹窗
（含双按钮）、展开的多附件列表、恢复出厂文案都已在 dev1 面板确认。

## 已知差异 / 下一阶段

- **页面正文的字号**：开发菜单/工厂测试/调试/版本升级已经切到 front2
  DevScaffold 的 2× 档位（`theme.type.dev*` + `DevPage`/`DevButton`/
  `NavCard`/`StatusPill`/`DevSlider`）；其余产品页仍以 `AppShell` 的全局
  `font.pixelSize: 54` 为基准，逐页改造时再统一。
- **首页**：内容已按 front2 布局重排（时钟/轮播/任务卡/220×220 3D 吉祥物/
  五连击开发入口，见 README）。左右滑进 plan/calendar、纵向滑进
  commitment/away、以及语音 CTA 的目标页还不存在，这轮有意没接，
  避免出现点不动的入口。
- **状态图标的形状**：Canvas 字形是按 Material 图标轮廓重画的近似，不是
  逐点导出的路径；尺寸和状态色已对齐，形状细节可能和 Flutter 版有差异。
- **页面外边距**：front2 的 `ScreenChrome` 是 32px（左/上/右）；现有 Qt
  页面各自用 24px/16px 的 margins，还没有统一套 `theme.spacing.screen*`。
  这属于逐页改造，和字阶一起做。
- **GlowTab 的页面构图**：组件已具备，页面还没有接。通知/prompt 浮层
  已经接上（见上节）。

## 验证

```bash
# 本机没有 Qt6 开发包；在 dev1（arm64，/opt/violoop-qt6）上构建
rsync -az --delete --exclude .git --exclude build --exclude output . dev1:edge-front3/
ssh dev1 'cd ~/edge-front3 && cmake -S . -B build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/opt/violoop-qt6 && cmake --build build'

# 离屏冒烟：QML 加载/token/Canvas 错误都会打到这里
ssh dev1 'cd ~/edge-front3/build && QT_QPA_PLATFORM=offscreen \
  LD_LIBRARY_PATH=/opt/violoop-qt6/lib timeout 8 ./violoop_edge_kiosk_qt'

# 截图（SIGUSR1，写到 /tmp/screenshot-*.png；AppShell 旋转 -90°，截图会转正）
```

设计系统页也可用 `EDGE_KIOSK_OPEN_PAGE=DevDesignPage.qml` 直接打开。

### 2026-12-02 验证与部署记录（dev1，arm64）

- `cmake` + `ninja` 全量构建通过（142 个目标，含 qmlcachegen/AOT）；
  `ctest` 2/2。
- 离屏 8 秒无 QML 错误；`SIGUSR1` 截图确认头部、字阶、按钮、任务卡、
  字形、设备胶囊、光晕都正常。
- **第一次真机部署失败**：安装 .deb 后截图里整个 header 消失。定位过程：
  同一二进制在 `QV4_FORCE_INTERPRETER=1` 下正常 → AOT 路径的问题；外部
  QML 探针能正常读到 `Theme.colors` → 单例对象本身没问题；只有从模块
  内部编译的 `AppShell` 读取时是 `undefined`。结论：qmlcachegen 把同模块
  的 QML 单例解析成了类型壳。增量构建的 `build/` 恰好沿用了旧缓存，所以
  之前的离屏测试误判为通过。
- **修复**：token 改成普通 QML 对象 `DesignTokens.qml`，`main.cpp` 创建
  一次后以 `theme` context property 注入；不再需要 `import EdgeFrontQt`，
  也不依赖 AOT 对 QML 单例的特殊处理。
- **第二次部署**：`dpkg -i` 覆盖 0.1.2，服务 active；真机截图头部恢复，
  主页 48–51 fps。再用一次性 systemd drop-in 设
  `EDGE_KIOSK_OPEN_PAGE=DevDesignPage.qml` 重启，截图确认设计系统页在
  真机 GPU 下正常；验证后删除 drop-in、重启回主页（截图与 `output/
  deploy-check/` 一起留档，`output/` 已 gitignore）。
- `qmllint` 对新增组件只剩本项目一贯的 `Unqualified access` 警告
  （`statusStore`/`theme` 等 context property），没有 Error。
