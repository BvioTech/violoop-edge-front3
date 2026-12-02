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

## Token：`qml/Theme.qml`

QML 单例（`pragma Singleton`，在 `CMakeLists.txt` 里用
`QT_QML_SINGLETON_TYPE` 注册）。页面只写 `Theme.colors.*`、
`Theme.type.*`、`Theme.spacing.*`、`Theme.radii.*`，不再写死十六进制色值
或字号。

> **踩过的坑**：模块内的 QML 文件必须显式写 `import EdgeFrontQt` 才能拿到
> `Theme` 的**单例实例**。只靠隐式导入时 `Theme` 会解析成一个没有属性的类型
> 壳，运行时每个 `Theme.colors.*` 都是 `Cannot read property … of undefined`
> —— 编译期和 QML 缓存生成都不报错，只有离屏/真机跑起来才看得到。因此所有
> 用到 token 的 `qml/*.qml` 文件顶部都有这行 import。

### 颜色（`Theme.colors`）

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

### 字阶（`Theme.type`）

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

字体族与 fallback 也照搬 front2：`Noto Sans CJK SC` → `DejaVu Sans` →
`Noto Sans Kannada` → `Noto Color Emoji`。`main.cpp` 在 `QGuiApplication`
之后用 `QFont::setFamilies()` 设同一串；`Theme.fontFamily` 只给显式需要
字体的组件用。

### 间距 / 圆角（`Theme.spacing`、`Theme.radii`）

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
| `StatusDot.qml`（改造） | `StatusDotIndicator` | 颜色改读 `Theme.colors` |
| `ActionCard.qml`（改造） | `StatusTile` 的卡片观感 | 颜色/圆角/标题字阶改读 token |
| `DevDesignPage.qml` | — | 仅供真机/离屏截图核对 token 与组件的开发页，从开发菜单进入 |

头部之外，`AppShell.qml` 的窗口底色改成 `Theme.colors.background`，
原来 64px 的深色状态条换成 112px 的 `AppHeader`（与页面同底色，不再是一
条独立横条）；`StatusHeader.qml` 已删除。

## 已知差异 / 下一阶段

- **页面正文的字号**：现有 30 多个页面仍以 `AppShell` 的全局
  `font.pixelSize: 54` 为基准，没有逐页换成 `Theme.type.*`。front2 的
  测试/调试页靠 Flutter `textScaler`（2×/4×）放大，Qt 这边没有等价机制；
  逐页改造时再决定是保留 54 基准还是引入页面级缩放。
- **首页**：仍是全屏 3D 吉祥物 + “开发”按钮，没有 front2 的时钟、轮播、
  任务卡、左右滑和隐藏五连击。下一阶段按 front2 布局重排，并把 3D 模型
  放进右上角机器人位。
- **状态图标的形状**：Canvas 字形是按 Material 图标轮廓重画的近似，不是
  逐点导出的路径；尺寸和状态色已对齐，形状细节可能和 Flutter 版有差异。
- **页面外边距**：front2 的 `ScreenChrome` 是 32px（左/上/右）；现有 Qt
  页面各自用 24px/16px 的 margins，还没有统一套 `Theme.spacing.screen*`。
  这属于逐页改造，和字阶一起做。
- **通知层 / 抽屉 / prompt 浮层 / GlowTab 的页面构图**：组件已具备，
  页面还没有接。

## 验证

```bash
# 本机没有 Qt6 开发包；在 dev1（arm64，/opt/violoop-qt6）上构建
rsync -az --delete --exclude .git --exclude build --exclude output . dev1:edge-front3/
ssh dev1 'cd ~/edge-front3 && cmake -S . -B build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/opt/violoop-qt6 && cmake --build build'

# 离屏冒烟：QML 加载/单例/Canvas 错误都会打到这里
ssh dev1 'cd ~/edge-front3/build && QT_QPA_PLATFORM=offscreen \
  LD_LIBRARY_PATH=/opt/violoop-qt6/lib timeout 8 ./violoop_edge_kiosk_qt'

# 截图（SIGUSR1，写到 /tmp/screenshot-*.png；AppShell 旋转 -90°，截图会转正）
```

设计系统页也可用 `EDGE_KIOSK_OPEN_PAGE=DevDesignPage.qml` 直接打开。

### 2026-12-02 验证记录（dev1，arm64）

- `cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_PREFIX_PATH=/opt/violoop-qt6` + `cmake --build build`：通过
  （142 个构建目标，含全部 QML 的 qmlcachegen）。
- `ctest`：2/2 通过。
- `QT_QPA_PLATFORM=offscreen` 跑 8 秒：**没有 QML 错误**（`TypeError`、
  `Cannot read property`、`ReferenceError`、模块加载错误均为 0），
  只有 Quick3D 在 offscreen 下不渲染的预期警告（
  `QSGRendererInterface::isApiRhiBased`）。
- `SIGUSR1` 截图（1240×1080，应用自己转正）：头部、设计系统页、字阶、
  PillButton、GlowTab、两种 TaskCard、状态字形、设备胶囊、弧形光晕都
  正常渲染；截图留在 `output/design-check/`（`output/` 已 gitignore）。
- 发现并修复的问题：只用隐式导入时 `Theme` 解析成类型壳、所有 token
  读取都是 `undefined`；给每个用到 `Theme` 的 QML 文件补
  `import EdgeFrontQt` 后正常。构建期和 qmlcachegen 都不会报这个错。
- `qmllint` 对新增组件只剩本项目一贯的 `Unqualified access` 警告
  （`statusStore` 等 context property），没有 Error。
