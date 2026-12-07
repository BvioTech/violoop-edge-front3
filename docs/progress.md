# 实现进度

> 2026-11-16 起应用从 `app/` 搬到了仓库根目录，`app/core/` 改名为 `src/`，
> 两个 spike 搬进了 `demos/`。下面的记录保留当时的写法：`app/…`、`core/…`、
> `../../qt3d-spike` 这类路径对应现在的 `…`、`src/…`、`demos/qt3d-spike`。

> 不是 `qt3d-spike`/`ui-interface-spike` 那种 findings 风格的真机验证记录，
> 是"做到哪了、哪些是占位、哪些跟 Flutter 原版有已知差异"的进度清单。
> 对应计划见对话历史里批准的 plan（主页/工厂测试/调试/版本和升级四块，
> 业务逻辑对齐、不要求视觉 1:1）。

## 范围边界（用户已确认）

- 主页不需要 1:1，只要左上角设备状态图标正确（其余内容，如建议卡片、
  日程轮播，这轮不做）。
- 其余页面不需要视觉 1:1，只要业务逻辑（调什么接口、状态判定、同步
  到后端）对齐。
- 工厂测试里 `audio`/`audioEcho` 不需要 QtMultimedia——确认音频播放/
  录音完全是后端做的（见 `core/RestClient.h` 和
  `qml/TestAudioEchoPage.qml` 的注释）。
- `/stress` 压力测试本轮只做占位页（`qml/TestStressPlaceholderPage.qml`），
  没有实现真实的 soak/aging 轮询状态机。
- 主页进入"开发菜单"用的是明显按钮，不是 edge-front2 那个连点 5 次
  机器人图片的隐藏手势（`qml/HomePage.qml`）。

## 架构

- `core/RestClient`、`core/SseClient`：从 `ui-interface-spike` 原样/近似
  搬入，已经真机验证过（见该 spike 的 `docs/findings.md`）。`RestClient`
  扩展了响应头和原始字节数（`audioEcho` 两步流程要用），超时从 5s 放宽
  到 65s（wifi 工厂扫描最长可能要 60 秒）。
- `core/StatusStore`：对应 `status_store.dart`，5 秒轮询
  `/status/{wifi,connectivity,hdmi,hardware,system}`。
- `core/TestVerdictStore`：对应 `test_store.dart` 的验证结果/同步部分
  （不含每个子页面自己的实时读数逻辑，那部分在各 QML 页面里）。
  `POST /factory-test/data` 的 wire 形状已经对照
  `../../device/server/handlers/factory_data.js`、
  `../../device/server/transports/factory_data_handler.js` 和
  `test_store.dart` 的 `_syncToBackend()`/`_snapshot()` 核对过，应该是
  对的（真机还没验证过外部采集工具真的认这个 slot，只验证了 HTTP 200）。
- `core/UpgradeStore`：对应 `upgrade_store.dart` 的轮询/推送合并、不可达
  宽限、失速检测、自适应轮询间隔全套规则，是这轮业务逻辑最复杂的一块。
  真机还没触发过真实升级或 `upgrade:progress` SSE 事件，只验证过
  `/upgrade/status`/`/upgrade/versions` 的 GET 和字段解析。
- 页面导航：`core/NavController`（纯 C++ `QObject`，`nav` context
  property）+ `AppShell.qml` 里一个 `Loader { source: nav.currentPage }`。
  每个页面用 `nav.push("X.qml")`/`nav.pop()`。这是试过三种机制之后定下来
  的——`pragma Singleton` 的 QML 单例和 `StackView.view` attached
  property 都在真机真实点击时出过"运行时报错但构建/加载完全正常"的坑，
  具体过程见下面"真机验证记录"2026-11-04 第二、三条。所有页面文件是
  flat 的 `app/qml/*.qml`（不用子目录，避免 QML 跨目录 import/qmldir 的
  已知坑）。
- `TestPageFrame.qml`/`ActionCard.qml`：共享外壳 + `default property
  alias ... .data`（不是 `.children`——否则放不进 `Connections`/`Timer`
  这类非 Item 的内联 helper，踩过这个坑，已经改对）。

## 接口对齐核实情况

真机 curl 核实过真实字段名/形状的端点（即"确认而不是猜"）：
`/status/{wifi,connectivity,hdmi,hardware,system}`、
`/upgrade/{status,versions}`、`/system/backlight`、
`/thermal/factory-test/fan`、`/light/factory-test/{solid,off,self-test}`、
`/wifi/factory-test/scan`、`/bluetooth/factory-test/scan`、
`/power/factory-test/check`、`/sign/factory-test/{ping,button}`、
`/usb-input/factory-test/probe`、`/audio/factory-test/{files,capture,
play-file}`、`/wifi/{scan,connect}`、`violoop-edge-llm` 的 `/health`。
只看过文档注释、没有真机 curl 验证返回值的端点（调试页的低风险卡片）：
`/sign/request-authorization`、`/audio/volume`、`/debug/push`、
`/upgrade/debug/progress`、`/ssh/{enable,disable}`、
`/system/factory-reset`——这些按文档注释里的 wire shape 实现，正确性
没有像其他端点那样逐字段核实过。

## 待机页（Away，3D 骨骼动画）

对应 edge-front2 的 `lib/pages/away/away_page.dart`，但那边播的是预渲染
MP4（`AwayVideoService`，libmpv），这边改成 `qml/AwayPage.qml` 用 Qt
Quick3D 的 `RuntimeLoader` 实时渲染 glTF 骨骼动画——`qt3d-spike` 整个
spike 存在的理由（见 `../../README.md` 的 GPL-3 许可说明：就是因为
Quick3D 的角色动画能力）。

- **模型资产**：`assets/away/CesiumMan.glb`，Khronos
  glTF-Sample-Models 的 CesiumMan（CC-BY 4.0），和 `qt3d-spike` 真机测试
  （含 6 小时长测）用的是同一个文件——占位，产品还没有正式的吉祥物 3D
  模型。用户已确认这个阶段先用占位模型把渲染管线/导航接起来，真实模型
  以后替换 `RuntimeLoader.source` 和这个文件即可。
- **入库方式用 git-lfs**（`.gitattributes` 追踪 `app/assets/**/*.{glb,
  gltf,bin}`），不是 `qt3d-spike/scripts/fetch-assets.sh` 那种"不入库、
  每次 checkout 自己下载"的 spike 做法——这次是要打进正式安装包的资产，
  必须是仓库里的真实内容，不能依赖构建时下载。相应地，`.github/
  workflows/ci.yml` 和 `build-release.yml` 的 `actions/checkout` 都加了
  `lfs: true`（默认不拉 LFS 内容，只会 checkout 出一个指针文件占位符，
  `qt_add_qml_module` 的 `RESOURCES` 会原样把这个指针文件编译进二进制，
  不会报错——真正打开会是 `RuntimeLoader` 的"No suitable reader found"
  这种容易误判成 Qt/Assimp 构建问题的糊涂报错，和 `fetch-assets.sh`
  当年踩过的截断下载是同一类坑，这次直接在 checkout 层拦住）。
- **动画循环**：`RuntimeLoader` 给 glTF 内置动画生成的
  `TimelineAnimation` 默认就是 `running: true` + `loops:
  Animation.Infinite`（`qtquick3d` 的 `createTimelineAnimation`），不需要
  Timer。但它**不是一个闭合的循环**：`CesiumMan.glb` 的 48 个关键帧在
  1/24s..2s（第一个关键帧不在 t=0），而时间轴跑 0..2000ms；
  `QQuickKeyframeGroup::evaluate()` 对"第一个关键帧之前"的帧是从属性的
  **动画前原始值**（骨骼静止/绑定姿态）插值过去的，所以每圈回绕时所有
  骨骼会瞬间弹回静止姿态、再用约 42ms 混回行走动作——每 2s 抽动一次，
  和其他 glTF 查看器里看到的完整循环不一样。修复：
  `core/ClipPlayer`（当时叫 `TimelineLoopCloser`，是个 context property）在
  模型加载成功后找到生成的 Timeline，给每个关键帧组在起始帧补一个取
  "最后一个关键帧的值"的关键帧，回绕处位置连续、周期仍是 2000ms。
  在开发机（amd64）用桌面版 Qt 6.8.3 离屏验证过：整个 app 编译通过；
  补之前第 1ms 的骨骼旋转是静止姿态，补之后与第 2000ms 连续，33 个
  关键帧组全部补上，重复调用返回 0。**真机也确认过**（2026-11-10，dev1，
  `violoop-qt6` 6.8.5-violoop3）：设备上构建安装后，用户肉眼确认待机页
  已能正确循环。另外确认过导入器丢弃"与前一
  帧相同的关键帧"这个行为对这个模型的影响可以忽略（四元数分量偏差
  < 0.005）。
- **进入方式**：从 `DevMenuPage.qml` 加一个按钮进，没有做
  edge-front2 那种基于空闲计时的自动触发/退出（这轮只要求做出
  "持续播放 3D 骨骼动画的 away 页面"本身，空闲检测是导航架构层面的
  新决定，没有一起做）。页面右下角一个"< 返回"按钮退出，同
  `HomePage.qml` 一贯的"用明显按钮不用隐藏手势"的路线（见该文件
  注释）。
- **可交互视角（2026-11-10）**：为了证明这是实时渲染的 3D 骨骼动画而不是
  视频，`AwayPage.qml` 的相机改成轨道相机：单指滑动绕人物旋转（yaw 不限、
  pitch 限制在 -60°..20°），双指捏合缩放（相机距离 1.5..8），松手 4 秒后
  缓动回默认视角（待机页不该停在某个奇怪角度）。默认视角与原来的固定
  相机完全一致（轨道中心 y≈0.58、距离≈3.55、俯角 10°）。左下角加了
  "暂停/播放"按钮，通过 `ClipPlayer` 的 `paused` 暂停
  `RuntimeLoader` 生成的 `TimelineAnimation`——暂停后仍可旋转查看定格
  姿态，作为"动画是运行时求值"的佐证。主光保持世界固定（明暗随视角
  变化本身也是证据），另加一盏弱补光避免转到背面全黑。**验证情况**：在开发机
  （amd64）的 `debian:bookworm` 容器里用系统 Qt 6.4.2 离屏验证过——整个
  app 编译通过、冒烟启动正常；另用一个临时测试程序直接加载
  `AwayPage.qml` 并注入模拟触摸：右滑 200px → yaw -80°、下滑 → pitch
  减小并在 -60° 处限位、双指张开 → 距离 3.55 → 1.66、点"暂停"后
  Timeline 的 `currentFrame` 不再变化、再点恢复、空闲后回到默认视角，
  全部通过。**真机（2026-11-10，dev1，
  Qt 6.8.5）**：设备上构建安装后用户实测"基本正确"，但发现滑动方向差了
  90°——`DragHandler.activeTranslation` 是窗口坐标系的，而 `AppShell.qml`
  把整个界面旋转了 -90°。改成用 `centroid.position`（页面自身坐标系）
  算位移，不硬编码角度；离屏在模拟 -90° 旋转的界面下验证过方向正确，
  已重新部署到 dev1，修正后的手感还没有得到用户确认。
  以后如果加"触摸任意处退出待机"，需要和这里的
  拖动手势区分点击/拖动。
- **还没有真机验证**：本地环境（开发机，amd64）没有 `violoop-qt6`
  （arm64-only），只能装系统 `qt6-quick3d-dev` 做离屏编译/加载检查，
  不能代表真机 GPU 渲染骨骼动画是否正常——不过这个具体组合
  （`RuntimeLoader` + `violoop-qt6` 渲染 `CesiumMan.glb` 骨骼动画）已经
  在 `qt3d-spike` 里用同一个文件真机验证过多轮（含 6 小时长测，见
  `../../qt3d-spike/docs/findings.md`），风险主要在"接入这个 app 的
  QML 页面结构/资源打包方式是否正确"，不在渲染能力本身。

## 已知差异 / 待办

- `TestUsbInputPage.qml` 的通过/不通过不会反映到状态点上——它的 testId
  `usbInput` 故意没有加进 `TestVerdictStore` 的 `kIds`（匹配 Flutter 把
  这个测试排除在汇总之外的行为），但 `TestPageFrame` 读
  `verdicts[testId]` 来着色状态点，所以这个页面的点永远是灰色，不影响
  实际测试结果展示。
- `DebugTouchPage.qml`/`TestTouchPage.qml` 的多点触摸还没有真机实测过
  （只做了 offscreen 加载检查，没有真实手指触摸验证 `TouchPoint` 的
  `pressure`/`ellipseDiameters` 是否真的有意义的数值——这台设备的触摸屏
  驱动可能不上报压力/椭圆，到时候这两个字段可能一直是 0）。
- `UpgradeStore` 的 `upgrade:progress` SSE 解析对 payload 到底是
  `{"progress": {...}}` 包一层还是字段直接摊平在事件本身，做了防御性兼容
  两种写法（见 `core/UpgradeStore.cpp` 构造函数注释），真机触发一次真实
  升级或 `/upgrade/debug/progress` 回放后需要确认实际是哪种、删掉没用的
  分支。
- 还没有做过真机 GPU 渲染 + 实际导航点击的端到端验证（只做了离屏加载
  检查，确认没有 QML 报错、`StatusStore` 真的连上了真实后端）。
- 待机页（`AwayPage.qml`）用的是占位 3D 模型，且没有空闲自动进入/退出
  （详见上面"待机页"一节）。

## 真机验证记录

### 2026-11-04：首次真机上屏，发现并修复一个导航架构 bug

临时顶替 `violoop-edge-kiosk.service` 跑真机（weston/kiosk-shell，复用
`app/scripts/launch-under-weston.sh`），第一次截图时主页**只有左上角状态
图标正确，中间内容区整个是黑的**——`StackView` 没有把 `HomePage.qml`
真的显示出来。

排查过程（加临时 `console.log` 诊断，不是看代码猜的）：

1. 先怀疑是旋转容器 `rotatedRoot` 的尺寸问题——`Component.onCompleted`
   里打印发现 `window.width/height` 已经是正确的 `1080/1240`，但
   `rotatedRoot.width/height`（绑定的是 `parent.height`/`parent.width`，
   `parent` 是 `window.contentItem`）在这个时间点还是 `0`。在 Wayland
   QPA 下，`contentItem` 的尺寸似乎会比 `window.width/height` 这两个
   字面量属性晚到——**改成直接绑定 `window.height`/`window.width`
   （引用 `id: window` 而不是泛泛的 `parent`）解决了尺寸问题**
   （`AppShell.qml` 里 `rotatedRoot` 的注释记录了这条）。
2. 尺寸修好以后，`StackView` 的宽高确实正确了（`1240x1016`），但
   `depth` 还是 `0`——`initialItem` 根本没有被真的 push 进去。
   再排查发现：`initialItem: Qt.resolvedUrl("HomePage.qml")`（传一个
   `QUrl`）会让 push **静默失败，没有任何报错/警告**；改成
   `initialItem: "HomePage.qml"`（直接传字符串）就正常了，`depth`
   变成 `1`，`currentItem` 是真实的 `HomePage` 实例。**没有彻底查清楚
   根因**（像是这个 Qt 版本的 `StackView` 处理 `QUrl` 类型的 `push`/
   `initialItem` 参数有问题，不是文档记录的已知限制），但现象和修法都
   在真机上反复验证过。`Nav.qml` 的 `push()` 原来也用
   `Qt.resolvedUrl()`，同一个坑，已经一并改成直接传字符串。
3. 顺手排查了一个调试工具坑：`weston-screenshooter -o <path>` 的
   `-o` 真的不是输出路径（这条 `qt3d-spike`/`ui-interface-spike` 的
   findings 已经记过），但这次还发现：**实际决定存到哪的是调用
   `weston-screenshooter` 这个客户端进程自己的 cwd**（不是 weston
   合成器的 cwd——一开始猜错了方向，`cd` 进 `RUN_DIR` 启动 weston
   完全没用）。截图前客户端这边 `cd` 到一个当前用户（`violoop`）有写
   权限的目录（比如 `/tmp`）才会成功，否则静默失败、`weston-
   screenshooter` 本身还是返回 0，不会报错。

修复后真机截图确认了 5 个代表性页面全部正确渲染，而且**显示的都是真实
后端数据**（不是占位符）：主页状态图标、开发菜单、工厂测试列表（19 项，
`boardProfile=VLA11` 正确触发了 LLM 模型项）、调试页全部卡片、版本页
（真实的升级进度/包版本号，和 `curl` 核实过的 `/upgrade/status`/
`/upgrade/versions` 完全对得上）、一个工厂测试详情页（设备信息，数据
和 `/status/system` 完全对得上）。验证完已恢复生产 Flutter kiosk。

**没有做的**：这次验证靠反复重建 `AppShell.qml` 的 `initialItem` 来
快速过一遍页面，不是真机手指触摸点击实际导航流程——`Nav.push()`/
`Nav.pop()` 的实际触摸跳转还没有真机点击验证过（原理上和 `initialItem`
同源的坑已经改成字符串了，但没有逐个点击 19+N 个页面入口确认每一个都能
点得进去）。

### 2026-11-04（同一天，第二次）：`Nav.push` 真机点击时是 "not a function"

用户部署后在设备上真的点了"开发菜单"按钮——**什么反应都没有**。
`app.log` 里有报错（之前的离屏/截图验证完全没碰到，因为那些验证都是靠
重写 `initialItem` 绕过了真实的点击路径）：

```
qrc:/EdgeFrontQt/qml/HomePage.qml:31: TypeError: Property 'push' of object Nav is not a function
```

`Nav.qml`（`pragma Singleton` 包一层 `QtObject`，内部定义
`function push(...)`）在构建/加载阶段完全正常——没有报错、没有警告（除了
一行很容易被忽略的 `qt.qml.diskcache: "pragma Singleton used with a non
composite singleton type Nav"`，这次事后才理解这行就是在说问题所在）。
按原来的假设，这类"pragma Singleton 的纯 QML 单例里定义的 `function`"
在 Qt 这个版本/构建的 qmlcachegen AOT 编译路径下似乎没有被正确识别为可
调用方法，运行时虽然能访问到 `Nav` 对象本身，但它的自定义函数调用不了。
没有继续深挖根因（比如换 `qt_policy QTP0001`/`QTP0004`、不让 qmlcachegen
预编译这一个文件之类的方向都没试），直接换了 Qt 官方自带的标准机制：
**`StackView` 自带的 `StackView.view` attached property**——任何被
`StackView` push 进去（含 `initialItem`）的页面，都能直接在自己内部用
`StackView.view.push(...)`/`StackView.view.pop()`，不需要任何自定义单例。
删掉了 `Nav.qml`，全仓库替换完（`HomePage`/`DevMenuPage`/
`TestLandingPage`/`DebugPage`/`DebugTouchPage`/`DebugWifiPage`/
`VersionPage`/`TestStressPlaceholderPage`/`TestPageFrame` 九个文件）。

**这里的教训记一下**：这类"构建成功、加载不报错，只有真机真实交互路径
才触发"的 bug，离屏/截图/`initialItem` 快速过页面这种验证方式完全覆盖
不到——下一步真的需要靠真机手指点击，把 19+N 个页面入口和每个页面的
"< 返回"按钮都点一遍确认。

### 2026-11-04（同一天，第三次）：`StackView.view` 也是 null，改用纯 C++ 导航

换成 `StackView.view.push(...)`/`StackView.view.pop()`（Qt 官方文档记录
的标准 attached property 机制）、删掉 `Nav.qml` 之后，用户真机点击**还是
没反应**。查日志：

```
qrc:/EdgeFrontQt/qml/HomePage.qml:31: TypeError: Cannot call method 'push' of null
```

`StackView.view` 这个 attached property 本身读出来是 `null`——不管页面是
`initialItem` 设置的，还是在 `StackView.Component.onCompleted` 里显式
`push("HomePage.qml")` 塞进去的（两种都试了，现象一样）。没有再继续深挖
这个 Qt 构建/版本具体是哪一层没把 attached property 接上。

**不再猜 QML 这边到底哪个机制能用**，直接换成纯 C++ 实现：
`core/NavController.h/.cpp`，一个普通 `QObject` + `Q_PROPERTY(QString
currentPage)` + 两个 `Q_INVOKABLE`（`push`/`pop`，内部一个
`QStringList` 当栈），注册成 `nav` context property——和 `restClient`/
`statusStore` 这些全程没出过问题的类是同一个模式。`AppShell.qml` 把
`StackView` 整个换成 `Loader { source: nav.currentPage }`。全部 9 个
调用 `StackView.view.push/pop` 的文件改回 `nav.push(...)`/`nav.pop()`。

这次在真机上自己先验证了一遍，没有直接丢给用户测第三次：往
`AppShell.qml` 临时加了个一次性 `Timer`（3 秒后模拟点击，调用
`nav.push("DevMenuPage.qml")`），真机跑起来看日志确认
`NavController: push "DevMenuPage.qml" (depth 1 -> 2)` 真的打出来了，
再截图确认页面真的切到了工厂测试/调试/版本和升级那个菜单——**这次是真的
验证过跳转本身**，不是只验证了某个页面单独能不能渲染。验证完删掉了这个
临时 Timer。`AppShell.qml` 的 `Loader` 保留了两行常驻日志
（`onSourceChanged`/`Loader.Error` 时打印），方便以后排查类似问题不用
再临时加。

`NavController::push()`/`pop()` 也各打一行 `qInfo()`（页面名 + 深度变化），
真机 `app.log` 里能直接看到完整的导航轨迹，不用再靠截图互相比对猜发生了
什么。

### 2026-11-04（同一天，第四次）：全局放大按钮，`Window.font` 把 kiosk 跑崩了

用户确认导航能点开了，接着要求"其他页面的按钮也都需要改大"。最省事的
做法是在根节点设一个全局 `font.pixelSize`，让所有没单独设字体的
Control（Button 等）自动继承变大——**但 `AppShell.qml` 的根节点是
`Window`，不是 `ApplicationWindow`，`Window` 根本没有 `font` 这个
属性**。这次改完**没有先离屏跑一下**就直接同步部署重启了真机 kiosk，
直接把 app 跑崩：

```
QQmlApplicationEngine failed to load component
qrc:/EdgeFrontQt/qml/AppShell.qml:37:5: Cannot assign to non-existent property "font"
```

退出码 255，systemd `Restart=on-failure` 每 5 秒重启一次，几分钟内撞上了
单元文件的 `StartLimitBurst=10`/`StartLimitIntervalSec=300`，服务进入
`failed`（"Start request repeated too quickly"），需要
`systemctl reset-failed` 才能再启动。**这是这几轮里唯一一次真的让 kiosk
服务进入故障态的失误**，根因就是改完 QML 没有按照一直在用的"先离屏跑一次
再碰真机"流程来，图快跳过了这一步。

修复：根节点从 `Window` 换成 `QtQuick.Controls` 的 `ApplicationWindow`
（宽高/可见性/颜色/标题这些属性完全兼容，其他什么都不用改），它专门带
`font` 属性用来给子控件做字体继承。改完先 `QT_QPA_PLATFORM=offscreen`
离屏跑通过，再同步真机、`systemctl reset-failed` 清掉故障计数、重启。

顺带把 `TestLandingPage.qml` 的表头高度（116→150）、`DebugTouchPage.qml`
的表头高度（96→120）、`DevMenuPage.qml` 四个按钮的宽高（280→380 宽，
新增 90 高）也跟着放大字体一起调了，避免被原来写死的小尺寸容器裁切。
`DebugPage.qml`/`VersionPage.qml` 用的是 `ActionCard` 自适应高度
（`implicitHeight: contentCol.implicitHeight + 32`），不需要动。

真机验证方式：没有直接让用户测——先用临时 `Timer` 链（`nav.push()`
依次模拟点开发菜单/工厂测试/调试/版本页）自己把主页、开发菜单、工厂测试
列表、调试页、版本页全部截图确认了一遍按钮不裁切、不出错，确认完删掉
临时 Timer 再正式部署。

### 2026-11-04（同一天，第五次）：所有按钮统一改成开发菜单按钮的大小

用户要求把其余页面的按钮都改成和"开发菜单"按钮一样大。把
`AppShell.qml` 的全局 `font.pixelSize` 从 26 直接提到 54（和开发菜单
按钮字号完全一致），`DevMenuPage.qml` 四个按钮的宽高也从 380×90 改成
字面匹配的 480×150。

这个字号跳得比上一轮大很多，之前只调整过几个页头的固定高度就够用，这次
必须系统性过一遍**所有**包含多个按钮的 `Row`：字号变这么大之后，好几个
页面原来并排放 3-5 个按钮的 `Row` 在 1240 逻辑宽度里铁定放不下。全部排查
一遍，把会溢出的 `Row` 换成 `Flow`（自动换行，不用手算每个按钮多宽）：
`TestLightPage.qml`（5 个按钮）、`TestDisplayPage.qml`（5 色块+1 退出，
6 个）、`TestAudioPage.qml`（3 个固定 + 动态列表）、`TestLandingPage.qml`
和 `VersionPage.qml` 的页头（原来是 `Row`，现在是 `Flow`，而且外层
`Rectangle` 的高度也从写死的数字改成 `headerCol.implicitHeight + 24`
跟着内容自适应，否则换行后两行内容会被原来写死的高度裁掉）。

过程中又在离屏测试阶段（这次**老老实实先跑了离屏检查，没有重蹈上一次
`Window.font` 的覆辙**）抓到一个真实问题：

```
qrc:/EdgeFrontQt/qml/TestLandingPage.qml:33:13: QML Flow: Cannot specify anchors for items inside Flow. Flow will not function.
```

`Flow` 的子项**不支持 `anchors`**（这是 QML `Flow` 的既定限制，不是
bug）——原来 `Row` 里有个 `Text` 用 `anchors.verticalCenter:
parent.verticalCenter` 跟按钮对齐，换成 `Flow` 之后这个 anchors 整个不生效，
警告说"Flow will not function"（意思是一旦检测到这个用法，这个 `Flow`
实例会整体退化、不再正常排布）。`TestLandingPage.qml` 和
`VersionPage.qml` 两处都有同样的写法，都改成去掉 `anchors.verticalCenter`、
用 `topPadding` 做一个还算过得去的顶对齐替代（不是像素级对齐，但这本来
就不要求视觉 1:1）。

验证方式：先离屏跑通过（这次真的先做了），再用临时 `Timer` 链在真机上
挨个跳转到风险最高的几个页面（`TestLandingPage`→`TestLightPage`→
`TestDisplayPage`→`TestAudioPage`→`DevMenuPage`→`VersionPage`）连续
截图——因为单次截图容易卡在两次跳转之间的空档，改成每隔 1.3 秒连续截 5
张的"连拍"方式，这次直接拍到了 `TestDisplayPage`（6 按钮正确换行，
`TestPageFrame` 的页头/描述/底部通过不通过按钮同时可见不重叠）和
`TestAudioPage`（含动态生成的播放按钮）两个最高风险页面的真实渲染效果，
确认都没有裁切、没有报错，才删掉临时 Timer 正式部署。

### 2026-11-04（同一天，第六次）：点"通过/不通过"自动跳转下一项测试

用户要求：工厂测试子页面点"通过"或"不通过"之后，应该直接跳到
`TestDefinitions.js` 顺序里的下一项，而不是停在当前页等操作员手动返回
列表再点下一个。

实现在 `TestPageFrame.qml`（所有 19+ 个子页面共用的外壳）里加一个
`goToNext()`：按 `TestDefinitions.js` 过滤后的顺序（同
`TestLandingPage.qml` 的过滤逻辑，含 VLA11 的 `llmModel` 条件显示）找到
当前 `testId` 的下一项，有就跳过去，没有（到最后一项，或者
`testId` 根本不在列表里——比如被故意排除在菜单外的
`TestUsbInputPage.qml`）就退回工厂测试列表页。"通过"和"不通过"两个按钮
都接上：先记录判定结果，再调用 `root.goToNext()`。

`NavController` 加了第三个操作 `replace()`：原来想用 `pop()` 接
`push()` 两步实现"换到下一页但深度不变"，但这两步是两次独立的
`currentPageChanged()` 信号，`AppShell.qml` 的 `Loader` 会先短暂渲染
一次 pop 之后露出来的工厂测试列表页，再渲染下一个测试页，真机上会看到
一闪而过的列表页。`replace()` 把"移除栈顶、压入新页"合并成一次信号发出，
从 `app.log` 里能看到类似
`NavController: replace "TestDeviceInfoPage.qml" -> "TestMemoryInfoPage.qml" (depth stays 2)`
这样的单条记录，没有闪烁。

验证方式：真机上用临时 `Timer` 模拟了"进入设备信息页 → 点通过"的完整
操作（直接调用 `testVerdictStore.setVerdict("device", "passed")` +
`pageLoader.item.goToNext()`，`pageLoader.item` 就是当前 `Loader` 加载出
来的那个 `TestPageFrame` 实例），确认 `app.log` 里真的打出了
`device -> memory` 的 `replace` 记录，并且截图确认页面真的切到了
"内存信息"（DDR/存储容量都是真实数据），删掉临时代码再正式部署。

### 2026-11-04（同一天，第七次）：内容文字也放大

用户确认按钮大小没问题了，要求内容文字（各页面的说明/数据/卡片标题等
`Text`）也跟着放大。这些文字之前大多数都单独写了 `font.pixelSize`
（12~26 不等，不受 `AppShell.qml` 全局按钮字号 54 的级联影响，因为显式
设置的字体优先级高于继承），所以按钮变大之后内容文字相对显得特别小。

批量按约 1.7~1.8 倍统一放大（`12→20 13→22 14→24 15→26 16→28 17→30
18→32 20→34 22→38 24→42 26→46`），分两阶段 sed 替换（先把每个原始数值
换成唯一占位符，再把占位符换成目标值）——不能直接一步替换，因为目标值
集合和原始值集合有重叠（比如 15 的目标是 26，但 26 本身也是一个真实存在
的原始值），一步到位会把不同来源的字号错误合并成同一个值。

放大后排查了几个原来写死高度的容器，确认文字不会被裁切：
`WifiScanList.qml` 的列表行（44→60，顺手把 SSID 文本的固定宽度
220→320 加宽）、`TestLandingPage.qml` 的工厂测试列表行（52→68）、
`DebugTouchPage.qml` 的页头（120→140）。

验证方式同上几轮：先离屏跑通过，再用临时 `Timer` 链在真机上依次跳转
`TestLandingPage`→`TestDeviceInfoPage`→`DebugPage`→`DebugWifiPage`→
`VersionPage`，这次用"连拍"方式（每 1.3 秒截一张、连续 6 张）盖住整个
跳转窗口，六张截图都确认内容文字变大后依然完整显示、没有被裁切，删掉
临时 Timer 再正式部署。

## 打包 / CI（2026-11-04）

> **2026-12-07 切机打包决策更新**：已从评估期切入正式替换阶段，下面的 2026-11-04 记录保留作历史参考。当前 `packaging/debian/control` 已显式声明 `Conflicts: violoop-edge-front, violoop-edge-kiosk`、`Replaces: violoop-edge-front, violoop-edge-kiosk` 与 `Provides: violoop-edge-kiosk`：
> - **安装期行为**：通过 `apt install violoop-edge-kiosk-qt`（或 `apt install ./output/violoop-edge-kiosk-qt_<ver>_arm64.deb`）安装时，APT 在同一事务中移除旧包 `violoop-edge-front`（由旧包自身卸载流程清理 `violoop-edge-kiosk.service`），随后本包 `postinst` 仅执行 `systemctl daemon-reload`、`systemctl enable violoop-edge-kiosk-qt.service` 与 `systemctl --no-block restart violoop-edge-kiosk-qt.service`，不跨包操作旧服务、不维护 marker 文件。
> - **直接 `dpkg -i`**：若旧包仍安装则会触发 `Conflicts` 拒绝安装，需改用 `apt install ./xxx.deb` 或先卸载 `violoop-edge-front`。
> - **回滚方式**：执行 `sudo apt install violoop-edge-front`，APT 依据虚拟包 `violoop-edge-kiosk` 的双向 `Conflicts`/`Replaces` 自动卸载 `violoop-edge-kiosk-qt`（`prerm` 执行 `systemctl disable --now violoop-edge-kiosk-qt.service`）并恢复 `violoop-edge-front`。
> - **跨仓前置条件**：新版 `violoop-device/debian/nfpm.yaml` 当前硬依赖 `violoop-edge-front (>= 0.3.21+94)`，整机推包前需同步将其调整为 `violoop-edge-kiosk-qt | violoop-edge-front (>= 0.3.21+94)`，避免 APT 事务冲突。

照抄 `../../edge-front2/scripts/build-deb.sh` + `.github/workflows/
build-release.yml` 的结构（同样是手工 `dpkg-deb --build`，没有
`debian/rules`/`dpkg-buildpackage`；同样在 `ubuntu-22.04-arm` 原生 arm64
runner 上跑，不做交叉编译；同样靠打 `v*` tag 触发、`workflow_dispatch`
只构建不发布；当时还带一步 HMAC webhook 通知 apt 仓，该 webhook 弃用后已删除）。
和 Flutter 版本比，这边简单很多——`qt_add_qml_module` 把整棵 QML 树编译
进了二进制本体（Qt Resource System），打包阶段不用像 Flutter bundle 那样
拷贝一堆松散文件，staging 树里就一个可执行文件。

关键决定：

- **依赖 `violoop-qt6`**（`BvioTech/violoop-qt-build` 发布、
  `qt3d-spike` 验证过修复了 GLES/ESSL100 bug 的那个包），不是系统
  `qt6-*` 包——后者会复现同一个 bug。确认过 `apt/repos.yaml`（独立的
  `BvioTech/apt` 仓库）已经在追踪这个包，CI 直接 `curl
  https://deb.violoop.ai/public-key.asc` 拿公钥、加源、`apt-get install
  violoop-qt6` 即可，不需要额外凭证（这是个公开只读的 apt 源）。
- **包名/服务名独立**：`violoop-edge-kiosk-qt` / 
  `violoop-edge-kiosk-qt.service`，**不对** `violoop-edge-front`（生产
  Flutter 包）设 `Provides`/`Replaces`/`Conflicts`——现在还是评估阶段，
  不应该让装这个包的人意外顶掉生产 kiosk。
- **`postinst` 不自动 `enable`/`start` 服务**（这点和 edge-front2 的
  `postinst` 不一样，是刻意的）：两个 kiosk 服务抢同一个
  `seat0`/`tty7`，装包就自动抢占生产服务是不可接受的。改用 systemd 层
  的 `Conflicts=violoop-edge-kiosk.service`（见
  `violoop-edge-kiosk-qt.service`）表达"这两个不能同时跑"，但启用/切换
  是操作员手动决定的事（`systemctl disable --now
  violoop-edge-kiosk.service && systemctl enable --now
  violoop-edge-kiosk-qt.service`）。
- CI 里加了一步**离屏冒烟测试**（`QT_QPA_PLATFORM=offscreen` 跑 5 秒，
  `timeout` 退出码 124 才算过）——这是这几轮真机排查吃过亏换来的经验
  （`Window` 没有 `font` 属性那次，构建/加载完全不报错，只有真机才炸），
  CI 里顺手把这类坑先拦一道。

**真机验证**：在 dev1 上跑了 `bash scripts/build-deb.sh arm64`，成功
产出 `violoop-edge-kiosk-qt_0.0.0_arm64.deb`（~170KB 控制区 + 约 1.1MB
单一可执行文件），`dpkg-deb -I`/`-c` 确认控制信息和文件布局都对。
**没有验证的**：真的 `dpkg -i` 安装这个包——这一步被会话的自动模式权限
分类器拦下了（远程 shell 写操作需要显式授权），没有强行绕过。结构性
检查（控制信息、文件列表）已经通过，但没有真机验证过 `postinst`
实际执行、依赖解析是否都满足——如果要继续往前推进这条打包链路，这步
最好让用户自己跑一次确认，或者明确给这个会话 remote shell 写权限。

### 2026-11-04（同一天）：CI 真机跑才发现两个坑，都靠真的触发 CI 查出来的

用户手动触发了 `build-release.yml`（`workflow_dispatch`），报错
"Unable to locate package violoop-qt6"。排查（不是猜）：

1. **直接 curl `deb.violoop.ai` 的 `Packages` 索引文件**（`dists/stable/
   main/binary-arm64/Packages`、`dists/testing/.../Packages`
   两个都查了），确认 `violoop-qt6` 真的不在这个 apt 源里——即使
   `apt/repos.yaml`（独立的 `BvioTech/apt` 仓库）确实在追踪它，即使
   `BvioTech/violoop-qt-build` 确实有一个正式的（非 draft/非
   prerelease）`v6.8.5-violoop3` release、带着期望的
   `violoop-qt6_*_arm64.deb` 资产，发布超过一天了。
2. 用 `gh run list --repo BvioTech/violoop-qt-build` 查那边的 CI，发现
   它的 release workflow **根本没有"通知 apt 服务"这一步**（不像这个
   仓库自己的 `build-release.yml` 有）——完全依赖 apt 服务自己的"每小时
   兜底同步"去发现新 release。同步了一天多还没捞到，具体是 apt 服务哪里
   出了问题不在这个仓库能查的范围内。

**修复**：不再依赖 `deb.violoop.ai`（CI 不应该依赖一个自己控制不了、
当前明显卡住了的第三方同步服务），改成直接从
`api.github.com/repos/BvioTech/violoop-qt-build/releases/latest` 解析
`violoop-qt6_*_arm64.deb` 资产的下载链接，`curl` 下来之后
`apt-get install -y ./文件.deb`（这个命令本来就会正常从 Ubuntu 自带源
解析 `Depends`，不需要额外的包源）。本地验证过这个 URL 解析逻辑和真实
下载都没问题，才改两个 workflow 文件。

修完这个之后重新触发，**暴露了第二个坑**：`cmake configure` 报
"Could NOT find EGL"/"Could NOT find GLESv2"，`Qt6Gui` 找不到。
`violoop-qt6` 包的 `Depends` 只列了运行时库（`libegl1`、`libgles2`
等），不含开发头文件——`Qt6Gui` 自己的 CMake 配置会transitively
`find_package()` EGL/GLESv2/XKB，这几个开发包不是 `violoop-qt6` 的责任，
是构建环境自己要装的。dev1 这台设备因为之前几轮 spike 已经装过
`libegl1-mesa-dev`/`libegl-dev`/`libgles-dev`，这个缺口一直没暴露，
干净的 GitHub Actions runner 上才第一次踩到。加了
`libegl1-mesa-dev libgles2-mesa-dev libxkbcommon-dev` 到两个 workflow
的构建工具链安装步骤。

两次修复都是**真的用 `gh workflow run` 触发、`gh run watch` 等到真实
结果**才确认修好的，不是改完猜应该行了就算完——第一次修复后重新触发，
"Install violoop-qt6" 这步确认过了，但下一步"离屏冒烟测试"的 cmake
configure 才炸出第二个坑；第二次修复后再触发，整条流水线（装依赖→
离屏冒烟测试→构建 `.deb`→校验和→上传产物）全部跑通，`release` job
按预期跳过（`workflow_dispatch` 触发不满足 `startsWith(github.ref,
'refs/tags/v')` 条件，这是故意的，不是 bug）。

## 2026-12-02：设计基准改为 edge-front2，先落地 token 与共享组件

设计师重新确认设计后，设计基准从"无设计稿、业务逻辑对齐即可"改成
**edge-front2 的既有设计**。用户确认分阶段推进，本轮只做设计系统和共享
组件，首页与其余业务页留到后面（见 `docs/design-system.md`）。

- 新增 `qml/DesignTokens.qml`：`AppColors` / `AppSpacing` / `AppTheme`
  的 textTheme 逐项搬过来，页面不再需要写死颜色和字号。它由 `main.cpp`
  启动时创建一次，以 `theme` context property 注入（不是 QML 单例，原因
  见下面的验证记录）。
- 新增共享组件：`AppHeader`（对应 `AppStatusHeader`，112px、40/24/40/20
  内边距、44px 图标间距、完整的 WiFi/云/HDMI/次输入/USB/配对口状态色
  规则）、`StatusGlyph`（Material Icons 在 Qt 没有，改用 Canvas 画六个
  字形）、`DevicePill`、`PillButton`、`GlowTab`、`TaskCard`、
  `DatePill`、`CornerTag`、`HiddenTapTarget`、`ArcGlowBackdrop`。
- `StatusStore` 增加 `GET /status/client` 的 `deviceName`（设备胶囊用），
  并在 `/status/hdmi` 的 `inputs[]` 里补 `bridge`/`isUsbcDp`（VLA11 的
  USB-C DP 图标要和普通输入区分）。
- `AppShell.qml` 换成 `theme.colors.background` + `AppHeader`，删掉原来的
  64px `StatusHeader.qml`；`main.cpp` 的全局字体族改成和 front2 一样的
  `Noto Sans CJK SC → DejaVu Sans → Noto Sans Kannada → Noto Color Emoji`。
- 开发菜单新增"设计系统"页（`DevDesignPage.qml`），是 token 与组件的
  画廊，不接业务，给真机和截图核对用。
- **验证**：dev1 上编译通过、`ctest` 2/2、离屏 8 秒无 QML 错误，
  `SIGUSR1` 截图确认头部/字阶/按钮/任务卡/字形/设备胶囊/光晕都正常。
- **部署踩坑**：按第一版（QML 单例）部署到 dev1 后，真机截图里整个
  header 消失。原因是 qmlcachegen 的 AOT 编译把同模块的 QML 单例解析成
  了类型壳，所有 token 读取都是 `undefined`；解释执行的离屏测试和增量
  构建的 `build/` 恰好都绕过了这条路径，所以没暴露。改成
  `main.cpp` 创建对象 + `theme` context property（运行时解析，和
  `nav`/`statusStore` 同机制）后重新打包部署，真机 header 和设计系统页
  都正常（48–51 fps），临时用 systemd drop-in 打开 `DevDesignPage.qml`
  验证后已删除并恢复主页。
- **尚未做**：页面正文逐页换字阶（现在仍以全局 54px 为基准）、
  plan/calendar/commitment/voice/通知层，以及主页左右滑/语音 CTA 的接线
  （目标页还没有）。

## 2026-12-02（下午）：主页按 edge-front2 布局重排

`qml/HomePage.qml` 从"全屏 3D 吉祥物 + 开发按钮"改成 front2 的首页结构：

- **内容**：32px 页边距的滚动 feed。160px 时钟 + 80px 秒（12h/24h 跟
  `/settings/display`，来自新的 `src/HomeStore`）；6 页轮播，每页按
  1100×446 比例、42px 圆角 + `borderSubtle` 细边；下面是建议卡（
  `/suggestion/list`）和日程卡（`/agenda/list`），有数据才显示，投影规则
  与 front2 的 `HomeStore.nextTasks` 一致（已执行的一次性任务剔除、
  upcoming 按时间升序、没有 upcoming 时退回全量）。
- **3D 吉祥物**：放在 front2 的 220×220 机器人位（top 12 / right 24），
  相机改为 4.00 / 0.92 / -3°，主视角的 `showFloor` 关掉、背景透明，
  因为原地板 shader 在近距取景下会铺满整个槽、显出方块；留出的余量也是
  给会移动的 clip（工作台那段会走到桌子前）用的。点七个区仍然触发
  `MascotDirector`，1.5 秒内五连击进开发菜单（替换原来的显式"开发"按钮）。
- **轮播素材**：`assets/home/card_task.png`、`card_case.png` 从 front2 搬来，
  是专有素材：不进 GPL 二进制，`main.cpp` 以文件 URL 交给 QML，构建时拷到
  可执行文件旁，deb 里装在 `/opt/.../assets/home/`（改动见 `CMakeLists.txt`、
  `scripts/build-deb.sh`、`packaging/debian/copyright`、`assets/home/LICENSES.md`）。
- **PerfOverlay**：不再常驻，只在 `perfRecorder.file` 非空（SIGUSR2 记录中）
  时显示；它的一秒 Timer 仍然负责给 perfRecorder 供数。

**真机验证（dev1）**：

- 离屏 8 秒无 QML 错误；`ctest` 2/2。
- 修了三处只有真机才看得到的问题：地板在 220 槽里显成方块（`showFloor`
  关掉）、`lineHeight: 1.0` 是比例模式不改变 `implicitHeight`（时钟行改成
  固定 160px 高）、相机太近会裁掉会走动的 clip（后拉到 4.00）。
- 端到端任务卡：用本机 RPC `agenda.create` 建了一条临时日程，5 秒内主屏幕
  出现 "Home card check / Scheduled tasks / Today 23:59 / START SOON"，
  随后 `agenda.delete` 删除，`/agenda/list` 回到空，主页卡片消失。
- 性能：`SIGUSR2` 记录 9 秒（`idle.sleep`），54.6–59.1 fps，CPU 17–21%，
  GPU 32–40%，SoC 45–46°C，RSS ≈ 370 MB。
- **没接**：左右滑进 plan/calendar、纵向滑进 commitment/away、语音 CTA；
  这些页还不存在，等它们落地后再接，避免假入口。

## 2026-12-02（下午二）：开发菜单/工厂测试/调试/版本升级统一到设计系统

四块开发工具页从 Qt 默认控件换成设计系统组件：

- 新增 `DevPage`（front2 DevScaffold 的等价壳层：2× 返回按钮、80px 标题、
  右侧动作区、可选 verdict pill）、`DevButton`（`PillButton` 的 2× 版本）、
  `DevSlider`（tokens 着色的滑块）、`NavCard`（标题+描述+状态点+chevron）、
  `StatusPill`（通过/不通过/待测）。`DesignTokens` 增加开发页 2× 字阶
  （`devTitle` 80、`devBody` 36、`devCaption` 36、`devBodySmall` 32、
  `devLabel` 48）。
- 开发菜单：标题 + 四张入口卡（工厂测试/调试/版本与更新/设计系统），
  描述文案取自 front2 的中文 l10n。
- 工厂测试：列表页改成"通过/不通过/待测/共"摘要 + 每项一张带 verdict
  圆点的 NavCard，重置全部/压力测试放到头部动作区；`TestPageFrame`
  统一成 DevPage + 描述 + 内容区 + 等宽的"不通过 / 通过"配色按钮
  （front2 `_PassFailBar` 的布局），19 个子页的按钮全部换成 `DevButton`、
  颜色改读 tokens、正文统一到 32px。
- 调试：DevPage + ActionCard + DevButton + DevSlider（音量）；触摸诊断、
  WiFi 配置、WifiScanList 一并换壳，WiFi 输入框也用了 tokens 背景/字号。
- 版本与更新：DevPage + 刷新/立即升级动作 + ActionCard，业务逻辑
  （UpgradeStore 的轮询/推送/失速规则）未动。
- **验证**：26 个开发页逐个离屏加载，0 个 QML 错误；dev1 上重新打包部署，
  真机截图确认开发菜单与工厂测试列表；临时 `EDGE_KIOSK_OPEN_PAGE`
  drop-in 已删除，服务恢复主页。
- **尚未做**：工厂测试列表的逐项描述（front2 的 `testNavDesc*` 文案还没
  搬）、其余产品页仍是 54px 全局字号。

### 2026-12-02：音频播放测试记录判定时自动停止播放

`TestPageFrame` 新增 `verdictRecorded(string verdict)` 信号，在记录通过/
不通过之后、`goToNext()` 之前发出。`TestAudioPage` 接这个信号
`POST /audio/factory-test/stop`——播放是设备侧 `aplay` 在循环，不主动停
会一直循环到下一页。

验证：用 `/tmp` 探针页（`import EdgeFrontQt`，实例化 `TestAudioPage` 后
`page.verdictRecorded("passed")`）在 dev1 离屏跑，后端确实收到
`/audio/factory-test/stop` 并回 `{"ok":false,"error":"nothing is playing"}`
（探针时没有在播放），说明信号到自动停止的链路是通的。

### 2026-12-02：录音回放测试修复（响应头大小写）

现象：录放回声测试只显示"录音完成"，从不回放。

根因：`QNetworkReply::rawHeaderPairs()` 返回的头名是**全小写**
（`x-saved`、`x-capture-ms`），而页面按 `headers["X-Saved"]` 取，拿到
`undefined`，于是 `lastSavedPath` 为空、不触发 `play-file`。curl 和后端
本身都正常（capture 返回 `X-Saved: /var/lib/violoop/audio-test.wav`），
只有 Qt 侧读不到。

修复：`RestClient` 在把响应头交给 QML 前统一规范成 HTTP 习惯的大小写
（`X-Saved`、`X-Capture-Ms`），并在 `TestAudioEchoPage` 里补了回放成功/
失败的状态显示；判定通过/不通过时也走 `verdictRecorded` 自动 stop。

验证：探针页实例化 `TestAudioEchoPage` 后发 `capture?ms=3000`，拿到
`lastSavedPath=/var/lib/violoop/audio-test.wav`、`statusText=回放中:
/var/lib/violoop/audio-test.wav`。dev1 已重新打包部署。

### 2026-12-02：移除 USB-A 测试

按用户要求删掉工厂测试里的 USB-A（id `usb`）：

- `TestDefinitions.js` 的列表项、`TestVerdictStore` 的 id、
  `qml/TestUsbPage.qml` 和 `CMakeLists.txt` 里的 QML 清单一起删除。
- 列表和汇总从 19 项变成 18 项（`通过 0 / 不通过 0 / 待测 18 / 共 18`），
  `POST /factory-test/data` 的快照也不再包含 `usb` 槽。
- `TestVerdictStore.h` 的注释记录了这是有意偏离 front2 的 19 段 shape：
  外部 QA 工具如果还按 19 段校验，需要同步删掉 `usb`。

验证：离屏打开 `TestLandingPage`，汇总显示 18/18，没有 QML 错误或
`unknown test id` 告警；dev1 已重新打包部署。

### 2026-12-02：显示测试全屏色块/灰阶 + 灯效逐珠测试

**显示测试**：之前色块只画在页面内容区里，也没有灰阶。现在帧序列和
front2 一致：黑 → 白 → 红 → 绿 → 蓝 → 16 级灰阶，点击切换，最后一击退出。
全屏由 `AppShell.qml` 里新增的 `ScreenOverlay` 层负责（C++ 对象
`src/ScreenOverlay.{h,cpp}`，位于 `rotatedRoot` 内、z 在页面之上），所以
它同时盖住顶部状态栏，并且跟随面板的 -90° 旋转。最初用 QtQuick.Controls
的 Popup 挂在窗口 Overlay 上，虽然也能盖满全屏，但不在旋转坐标系里，灰阶
条带会横竖颠倒，已弃用。

**灯效测试**：`solid` 改成 front2 的逐灯珠 `POST /light/factory-test/pixel`
（`{index, color:[r,g,b], holdMs:0}`），页面是"关闭灯带 + 红/绿/蓝 × 1/2/3
号灯珠"的 3×3 按钮，并显示后端回包。`holdMs: 0` 让颜色保持到下一个命令，
避免自动模式把刚点亮的灯珠切走；离开页面时自动 `off`，不让保持态留在设备上。

验证：红色帧全屏 1240×1080、无 header；灰阶是 16 条水平条带、方向正确；
`pixel` 请求返回 `{"ok":true,...}`，灯效页 3×3 按钮布局正常；dev1 已重新
打包部署。**物理 LED 是否点亮无法远程观察**，但接口和 ambilightd 命令都已
经到达（daemon 不逐条记命令日志）。

### 2026-12-02：全局弹窗（prompt 层）

按 front2 的 `NotificationLayer`/`NotificationDrawer`/`GlobalPromptDrawer`
实现设备屏幕上的全局弹窗：

- 新增 `qml/PromptLayer.qml`（挂在 `AppShell.rotatedRoot`，z 900，共享
  遮罩 + ambient / keygen / authorization 三个槽）、`PromptDrawer.qml`
  （下滑入场、teal/amber 渐变、hero、标题、内容槽、底部 action、吉祥物
  探头）、`PromptAttachments.qml`/`PromptAttachmentCard.qml`（单文件 /
  折叠叠卡 / 展开列表）、`PromptSummaryPill.qml`、`PromptActionButton.qml`、
  `PromptGlyph.qml`，以及开发菜单里的 `PromptPreviewPage.qml`。
- 新增 `src/PromptStore.{h,cpp}`：把统一 `notification` 事件、
  `factory-reset:result`、`/sign/authorize-status` 解释成 QML 直接绑定的
  map；`activate("decline")` → `POST /sign/authorize-reject`；toast 的
  `durationSec` 由 store 自己的 `QTimer` 关闭。`main.cpp` 只做接线，保持
  和 `MascotInputs` 一样的“网络在 main、逻辑可单测”结构。
- 弹窗素材 `assets/prompt/{notif_hero,notif_approve_hero,robot}.png`
  是 front2 的专有图，按既有规则随包安装、不进二进制
  （`assets/prompt/LICENSES.md`、`packaging/debian/copyright`、
  `scripts/build-deb.sh` 同步）。
- 新增 `tests/test_prompt_store.cpp`（事件解析、toast 超时、keygen
  resolved 停留、授权拒绝与重连快照）；`ctest` 3/3。

真机（dev1）验证：`POST /notify` 推一条 6 秒 toast，面板上出现 teal 弹窗、
6 秒后自行收起；`EDGE_KIOSK_PREVIEW_PROMPT=approvalTwo/infoManyExpanded/
factoryArmed` 分别确认了 amber 双按钮、展开的多附件高度、恢复出厂文案；
开发菜单的“全局弹窗”预览页正常打开（7 个变体，页面可滚动）。

**AOT 坑（第二次）**：Figma 的标题左右渐隐（`MultiEffect` 遮罩）在真机上
标题整段不可见，已改成纯白标题；抽屉背景高度原本绑 positioner 的
`height`/`implicitHeight`，真机上摘要胶囊/正文晚一拍落位时背景会短一截，
改读 `childrenRect.height` 后正常。toast 的自动关闭也从 QML `Timer` 挪进
`PromptStore`，避免同类时序问题。

### 2026-12-07：P0 切机能力补齐（i18n / 压力与老化测试 / BootGate / 正式打包替换）

- **国际化（i18n）**：新增 `src/LocaleStore.{h,cpp}`（`GET /settings/language` + SSE `settings:language` 热切换与重连重同步）与 `qml/L10n.qml`（`i18n` context property），`PromptStore` 支持运行时切语种原地刷新已展示弹窗。
- **压力与联合老化测试（`/stress`）**：新增 `src/StressStore.{h,cpp}` 与 `qml/TestStressPage.qml`，删除旧占位页 `qml/TestStressPlaceholderPage.qml`；前端对 NPU `concurrency` 限制在 `1..16` 防止误输入大值拖垮设备。
- **BootGate 启动遮罩**：`HomeStore` 新增 `displaySeeded`，`AppShell.qml` 在 `statusStore.ready && localeStore.seeded && homeStore.displaySeeded` 就绪前展示启动遮罩（3s 兜底，无人值守截图环境变量下旁路）。
- **正式打包替换**：`packaging/debian/control` 补齐 `Conflicts`/`Replaces`/`Provides` 实现 APT 事务级旧包移除与 `apt install violoop-edge-front` 双向回滚，`postinst`/`prerm` 保持只管理本包自身 unit。
