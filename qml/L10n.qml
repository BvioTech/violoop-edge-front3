import QtQuick

// Reactive bilingual UI strings (zh / en), driven by `localeStore.isZh` and
// exposed as the `i18n` context property from main.cpp (same pattern as
// `theme` / DesignTokens.qml so qmlcachegen on ARM64 resolves bindings cleanly).
QtObject {
    id: root

    readonly property bool zh: localeStore.isZh

    // Home & Mascot -----------------------------------------------------------
    readonly property string loadingModel: zh ? "模型加载中…" : "Loading model…"
    readonly property string modelLoadFailed: zh ? "模型加载失败" : "Failed to load model"
    readonly property string homeSuggestionTag: zh ? "建议" : "Suggestion"
    readonly property string homeSuggestionAction: zh ? "开始" : "START"
    readonly property string homeScheduledTag: zh ? "定时任务" : "Scheduled tasks"
    readonly property string homeScheduledAction: zh ? "即将开始" : "START SOON"
    readonly property string homeNoUpcomingRun: zh ? "暂无下次执行" : "No upcoming run"
    readonly property string homeToday: zh ? "今天" : "Today"
    readonly property string homeTomorrow: zh ? "明天" : "Tomorrow"

    // Developer menu ----------------------------------------------------------
    readonly property string devMenuTitle: zh ? "开发者入口" : "Developer Menu"
    readonly property string devFactoryTestTitle: zh ? "工厂测试" : "Factory Tests"
    readonly property string devFactoryTestDesc: zh
        ? "逐项硬件自检：PING / 采集 / NPU / 灯条 / 风扇 等"
        : "Hardware self-tests: PING, capture, NPU, LED strip, fan, and more"
    readonly property string devDebugTitle: zh ? "调试" : "Debug"
    readonly property string devDebugDesc: zh
        ? "设备状态、授权、SSH、触摸调试与 WiFi 配网"
        : "Device status, authorization, SSH, touch diagnostics, and WiFi setup"
    readonly property string devVersionTitle: zh ? "版本与更新" : "Version & Updates"
    readonly property string devVersionDesc: zh
        ? "查看版本信息并触发 OTA 升级"
        : "View installed versions and trigger OTA upgrades"
    readonly property string devDesignTitle: zh ? "设计系统" : "Design System"
    readonly property string devDesignDesc: zh
        ? "设计 token 与共享组件画廊，仅供开发/设计核对"
        : "Design tokens and shared component gallery"
    readonly property string devPromptPreviewTitle: zh ? "全局弹窗" : "Prompt Preview"
    readonly property string devPromptPreviewDesc: zh
        ? "首页弹窗 / 审批弹窗 / 授权与按键提示的样式预览"
        : "Preview info, approval, authorization, and hardware-button drawers"

    // Factory test landing ----------------------------------------------------
    readonly property string testResetAll: zh ? "重置全部" : "Reset All"
    readonly property string testStressEntry: zh ? "压力测试" : "Stress Test"
    readonly property string backLabel: zh ? "返回" : "Back"

    // Stress / Aging page -----------------------------------------------------
    readonly property string stressTitle: zh ? "压力 / 老化测试" : "Stress & Burn-in"
    readonly property string stressIntro: zh
        ? "全机同时只能运行一项压测/老化任务，运行期间每 2 秒轮询一次状态。"
        : "Only one soak or burn-in runs machine-wide; status polls every 2s while active."
    readonly property string stressRunning: zh ? "运行中" : "Running"
    readonly property string stressLastRun: zh ? "最近一次记录" : "Last Run"
    readonly property string stressNoHistory: zh ? "暂无历史压测记录" : "No recorded runs yet"
    readonly property string stressStatusIdle: zh ? "空闲" : "Idle"
    readonly property string stressStart: zh ? "开始" : "Start"
    readonly property string stressStarting: zh ? "启动中…" : "Starting…"
    readonly property string stressStop: zh ? "停止" : "Stop"
    readonly property string stressStopping: zh ? "停止中…" : "Stopping…"
    readonly property string stressFieldEndReason: zh ? "结束方式" : "End reason"
    readonly property string stressFieldElapsed: zh ? "已运行时长" : "Elapsed"
    readonly property string stressFieldEndedAt: zh ? "结束时间" : "Ended at"
    readonly property string stressFieldTemp: zh ? "SoC 温度" : "SoC temp"
    readonly property string stressFieldTempMax: zh ? "最高温度" : "Peak temp"
    readonly property string stressEndStopped: zh ? "手动正常停止" : "Stopped cleanly"
    readonly property string stressEndInterrupted: zh ? "异常中断（掉电或被杀）" : "Interrupted"
    readonly property string stressSubHealthy: zh ? "正常" : "Healthy"
    readonly property string stressSubStopped: zh ? "已停止" : "Stopped"
    readonly property string stressSubNotInRun: zh ? "未启用" : "Not in run"
    readonly property string stressCardAging: zh ? "综合老化测试" : "Combined Burn-in"
    readonly property string stressCardAgingDesc: zh
        ? "同时拉起 ~80% CPU+内存负载、音频录放回声循环与常亮白灯"
        : "Runs ~80% CPU+memory load, audio echo loop, and solid-white LED together"
    readonly property string stressCardCpu: zh ? "CPU 压测" : "CPU Stress"
    readonly property string stressCardCpuDesc: zh
        ? "纯 CPU 计算满载压测（stress-ng cpu workers）"
        : "CPU compute soak (stress-ng CPU workers)"
    readonly property string stressCardMem: zh ? "内存压测" : "Memory Stress"
    readonly property string stressCardMemDesc: zh
        ? "内存分配与读写压测（stress-ng vm worker）"
        : "Memory allocation and bandwidth soak (stress-ng VM worker)"
    readonly property string stressCardCpuMem: zh ? "CPU + 内存组合" : "CPU + Memory"
    readonly property string stressCardCpuMemDesc: zh
        ? "CPU、VM 与矩阵计算联合压测"
        : "Combined CPU, VM, and matrix compute soak"
    readonly property string stressCardIo: zh ? "存储 I/O 压测" : "Storage I/O"
    readonly property string stressCardIoDesc: zh
        ? "持续随机混合读写（fio，256 MB 工作集）"
        : "Continuous mixed random I/O soak (fio, 256 MB working set)"
    readonly property string stressCardNpu: zh ? "NPU 压测" : "NPU Stress"
    readonly property string stressCardNpuDesc: zh
        ? "持续推理压测 RK3576 NPU 核心"
        : "Continuous inference load against RK3576 NPU cores"
}
