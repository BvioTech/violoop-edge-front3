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
    readonly property string homeHangupNotice: zh ? "已挂断，任务继续在后台执行" : "Call ended — task continues in background"
    readonly property string homeReconnectNotice: zh ? "网络波动，正在重连…" : "Unstable network, reconnecting…"
    readonly property string voicePhaseConnecting: zh ? "连接中…" : "Connecting…"
    readonly property string voicePhaseListening: zh ? "聆听中" : "Listening"
    readonly property string voicePhaseThinking: zh ? "思考中…" : "Thinking…"
    readonly property string voicePhaseSpeaking: zh ? "回复中" : "Speaking"
    readonly property string voicePhaseWorking: zh ? "执行中…" : "Working…"
    readonly property string homeTasksEntry: zh ? "任务进度" : "Task progress"
    readonly property string homeLedgerEntry: zh ? "台账" : "Ledger"
    readonly property string homeViewLedger: zh ? "查看台账" : "View ledger"

    // Proactive Home card (aligned with PC island.proactive copy)
    readonly property string proactiveLabel: zh ? "主动建议" : "Proactive"
    readonly property string proactiveDoIt: zh ? "开始任务" : "Start task"
    readonly property string proactiveStarting: zh ? "正在启动任务" : "Starting task"
    readonly property string proactiveViewTask: zh ? "查看任务" : "View task"
    readonly property string proactiveViewResult: zh ? "查看结果" : "View result"
    readonly property string proactiveRetry: zh ? "重试" : "Try again"
    readonly property string proactiveDismiss: zh ? "暂不需要" : "Not now"
    readonly property string proactiveDraftReady: zh ? "草稿已备好" : "Draft ready"
    readonly property string proactiveDraftLabel: zh ? "Vio 草稿" : "Vio draft"
    readonly property string proactiveFileLabel: zh ? "附件" : "Attachment"
    readonly property string proactiveStandbyChannelConnected: zh ? "静默待命中" : "Standing by"
    readonly property string proactiveStandbyChannelOffline: zh ? "未连接电脑" : "Desktop offline"
    readonly property string proactiveInviteTitle: zh ? "暂无新的主动建议" : "No proactive suggestions yet"
    readonly property string proactiveInviteBodyNeutral: zh
        ? "有可帮忙的事会主动提醒你，现在也可以直接语音叫我。"
        : "I’ll speak up when I can help, or talk to me anytime."
    readonly property string proactiveInviteBodyConnected: zh
        ? "已连接电脑，有可帮忙的事会主动提醒你。"
        : "Desktop connected — I’ll speak up when I can help."
    readonly property string proactiveInviteBodyOffline: zh
        ? "连接电脑后开启主动协作，现在也可以直接语音叫我。"
        : "Connect your computer for proactive help, or talk to me anytime."
    readonly property string proactiveInviteCta: zh ? "和 Vio 说" : "Talk to Vio"
    readonly property string proactiveStartFailed: zh ? "这项任务暂时无法启动。" : "Couldn’t start this task."

    function proactiveSendTo(name) {
        return zh ? ("发给 " + name) : ("To " + name)
    }

    // Schedule & helper messages (home-feed.js)
    readonly property string helperMessageLabel: zh ? "日程消息" : "Schedule updates"
    readonly property string helperSetupCopy: zh ? "可以去设置一下日程或小帮手哦" : "You can set up a schedule or helper."
    readonly property string helperSetupCta: zh ? "去设置" : "Set up"
    readonly property string helperSetupModalTitle: zh ? "设置日程与小帮手" : "Set up schedules & helpers"
    readonly property string helperSetupModalBody: zh
        ? "你可以在电脑端 Violoop 中创建和管理小帮手与定时日程，也可以直接通过语音告诉 Vio 你想设置的定时任务。"
        : "You can create and manage helpers and schedules in the Violoop desktop app, or tell Vio by voice what schedule you’d like to set up."
    readonly property string helperSetupModalVoiceCta: zh ? "语音创建日程" : "Set up by voice"
    readonly property string helperSetupModalClose: zh ? "关闭" : "Close"
    readonly property string helperMarkRead: zh ? "知道了" : "Got it"
    readonly property string helperMarkingRead: zh ? "正在标记…" : "Marking as read…"
    readonly property string helperMarkReadFailed: zh
        ? "这条消息未能标记为已读，请重试。"
        : "Couldn’t mark this message as read. Try again."
    readonly property string scheduleBackHome: zh ? "返回首页" : "Home"
    readonly property string scheduleMarkReadNext: zh ? "知道了 · 下一条" : "Got it · Next"
    readonly property string scheduleAllCaughtUp: zh ? "已全部查看" : "All caught up"
    readonly property string scheduleStandbyTitle: zh ? "日程与小帮手运行中" : "Schedules & helpers active"
    readonly property string scheduleReviewHint: zh ? "定时日程运行中 · 点击回看最近早报" : "Active · Tap to review latest"
    readonly property string scheduleStandbyHint: zh ? "新消息将在触发后自动播报" : "New updates will appear here"
    readonly property string scheduleReviewTag: zh ? "最近已读" : "Previously read"

    function scheduleNextPrefix(title) {
        return zh ? ("下次播报 · " + title) : ("Next · " + title)
    }

    function scheduleReviewNamed(title) {
        return zh ? ("点击回看 · " + title) : ("Tap to review · " + title)
    }

    function scheduleUnreadCount(count) {
        return zh ? (count + " 条未读") : (count + " unread")
    }

    function scheduleMoreUnread(remaining, nextTitle) {
        if (zh)
            return nextTitle ? ("还有 " + remaining + " 条未读：" + nextTitle) : ("还有 " + remaining + " 条未读")
        return nextTitle ? (remaining + " more: " + nextTitle) : (remaining + " more unread")
    }

    function formatClockDateOnly(d) {
        const monthsEn = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                          "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        if (zh)
            return (d.getMonth() + 1) + "月" + d.getDate() + "日"
        return monthsEn[d.getMonth()] + " " + d.getDate()
    }

    function formatClockWeekday(d) {
        const weekdaysZh = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        const weekdaysEn = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return zh ? weekdaysZh[d.getDay()] : weekdaysEn[d.getDay()]
    }
    readonly property string recentChatUntitled: zh ? "未命名聊天" : "Untitled chat"
    readonly property string chatLoading: zh ? "正在加载对话…" : "Loading conversation…"
    readonly property string chatLoadFailed: zh ? "这条聊天加载失败。" : "Couldn’t load this chat."
    readonly property string chatEmpty: zh ? "暂无可显示的消息。" : "No messages to show yet."
    readonly property string chatRoleUser: zh ? "你" : "You"

    function formatHomeTime(ms) {
        if (!ms || ms <= 0)
            return ""
        const d = new Date(ms)
        const now = new Date()
        const hh = d.getHours() < 10 ? ("0" + d.getHours()) : ("" + d.getHours())
        const mm = d.getMinutes() < 10 ? ("0" + d.getMinutes()) : ("" + d.getMinutes())
        const sameDay = d.getFullYear() === now.getFullYear()
                        && d.getMonth() === now.getMonth()
                        && d.getDate() === now.getDate()
        if (sameDay)
            return homeToday + " " + hh + ":" + mm
        if (zh)
            return (d.getMonth() + 1) + "月" + d.getDate() + "日 " + hh + ":" + mm
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return months[d.getMonth()] + " " + d.getDate() + " " + hh + ":" + mm
    }

    function formatUpcomingTime(ms, nowDate) {
        if (!ms || ms <= 0)
            return ""
        const d = new Date(ms)
        const now = nowDate || new Date()
        const hh = d.getHours() < 10 ? ("0" + d.getHours()) : ("" + d.getHours())
        const mm = d.getMinutes() < 10 ? ("0" + d.getMinutes()) : ("" + d.getMinutes())
        const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        const targetStart = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        const diffDays = Math.round((targetStart - dayStart) / 86400000)
        if (diffDays === 0)
            return (zh ? "今天 " : "Today ") + hh + ":" + mm
        if (diffDays === 1)
            return (zh ? "明天 " : "Tomorrow ") + hh + ":" + mm
        if (zh && diffDays === 2)
            return "后天 " + hh + ":" + mm
        if (zh)
            return (d.getMonth() + 1) + "月" + d.getDate() + "日 " + hh + ":" + mm
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return months[d.getMonth()] + " " + d.getDate() + " " + hh + ":" + mm
    }

    // Agent task card (HomePage) ----------------------------------------------
    readonly property string agentTaskDefaultTitle: zh ? "正在处理任务" : "Working on task"
    readonly property string agentTaskCompleted: zh ? "已完成" : "Completed"
    readonly property string agentTaskRunning: zh ? "Agent 执行中" : "Agent running"
    readonly property string agentTaskRunningShort: zh ? "执行中" : "Running"
    readonly property string agentTaskDoneSummary: zh ? "任务已完成" : "Task completed"
    readonly property string agentTaskRunningFallback: zh ? "Agent 正在后台处理任务…" : "Agent is working in the background…"
    readonly property string agentTaskDoneBadge: zh ? "已完成" : "DONE"
    readonly property string agentTaskWorkingBadge: zh ? "进行中" : "WORKING"

    function agentTaskAllStepsDone(total) {
        return zh ? ("已完成全部 " + total + " 个步骤") : ("Completed all " + total + " steps")
    }

    function agentTaskStepLine(idx, total, title) {
        return zh ? ("步骤 " + idx + "/" + total + " · " + title)
                  : ("Step " + idx + "/" + total + " · " + title)
    }

    function agentTaskStepsCount(done, total) {
        return zh ? ("已完成 " + done + " / " + total + " 步")
                  : (done + " / " + total + " steps")
    }

    // Task Stage page (VioLoop-Box-UI task-stage-view.js) ---------------------
    readonly property string stageTitle: zh ? "任务进度" : "Task progress"
    readonly property string stageFilterAll: zh ? "全部" : "All"
    readonly property string stageFilterActive: zh ? "进行中" : "Active"
    readonly property string stageFilterAttention: zh ? "待处理" : "To review"
    readonly property string stageFilterFinished: zh ? "已完成" : "Done"
    readonly property string stageStatusRunning: zh ? "执行中" : "Running"
    readonly property string stageStatusWaitingReply: zh ? "等待你回复" : "Waiting for reply"
    readonly property string stageStatusDone: zh ? "已完成" : "Completed"
    readonly property string stageStatusError: zh ? "失败" : "Failed"
    readonly property string stageStatusApproval: zh ? "等待你确认" : "Needs approval"
    readonly property string agentTaskReplyHint: zh ? "请在电脑端回复后继续" : "Reply on desktop to continue"
    readonly property string agentTaskConfirmHint: zh ? "请确认后继续执行" : "Confirm to continue"
    readonly property string agentTaskWaitingReplyFallback: zh ? "Vio 正在等你补充信息，回复后立即继续执行。" : "Vio is waiting for your reply to continue."
    readonly property string agentTaskWaitingApprovalFallback: zh ? "当前操作需要你确认后才会继续执行。" : "Waiting for your confirmation before continuing."
    readonly property string stageActivePromptLabel: zh ? "等待回复" : "Waiting for you"
    readonly property string stageApprovalPromptLabel: zh ? "需要确认" : "Confirmation needed"
    readonly property string stageStepProgressLabel: zh ? "执行步骤" : "Execution steps"
    readonly property string stageWorkingDetail: zh ? "Agent 正在处理任务，完成后会自动更新结果。" : "Agent is working on this task."
    readonly property string stageExpand: zh ? "展开" : "Expand"
    readonly property string stageCollapse: zh ? "收起" : "Collapse"
    readonly property string stageEmpty: zh ? "暂无任务" : "No tasks here"
    readonly property string stageNoDetail: zh ? "暂无更多详情" : "No additional details yet"
    readonly property string stageCurrentActivity: zh ? "当前操作" : "Current activity"
    readonly property string stageFailedActivity: zh ? "失败的操作" : "Failed activity"
    readonly property string stageResultsHeading: zh ? "执行结果" : "Results"
    readonly property string stageStepsHeading: zh ? "步骤列表" : "Steps"
    readonly property string stageOtherSteps: zh ? "其他步骤" : "Other steps"
    readonly property string stageStepDone: zh ? "已完成" : "Completed"
    readonly property string stageStepRunning: zh ? "执行中" : "Running"
    readonly property string stageStepQueued: zh ? "待执行" : "Queued"
    readonly property string stageStepFailed: zh ? "失败" : "Failed"
    readonly property string stageStepSkipped: zh ? "已跳过" : "Skipped"
    readonly property string stageStepsUnit: zh ? "步" : "steps"
    readonly property string stageInProgressMeter: zh ? "执行中" : "In progress"

    // Unified task & proactive ledger page ------------------------------------
    readonly property string ledgerTitle: zh ? "任务台账" : "Task ledger"
    readonly property string ledgerEmpty: zh ? "暂无任务或主动事项记录。" : "No tasks or proactive items yet."
    readonly property string ledgerLoading: zh ? "加载中…" : "Loading…"
    readonly property string ledgerRefreshFailed: zh ? "刷新失败，正在重试…" : "Failed to refresh, retrying…"
    readonly property string ledgerDefaultTitle: zh ? "主动建议" : "Suggestion"
    readonly property string ledgerStatePreparing: zh ? "准备中" : "Preparing"
    readonly property string ledgerStateRunning: zh ? "执行中" : "Running"
    readonly property string ledgerStateWaitingReply: zh ? "等待你回复" : "Waiting for reply"
    readonly property string ledgerStateOffer: zh ? "待确认" : "Pending"
    readonly property string ledgerStateReady: zh ? "已备好" : "Ready"
    readonly property string ledgerStateCompleted: zh ? "已完成" : "Completed"
    readonly property string ledgerStateConfirmed: zh ? "已确认" : "Confirmed"
    readonly property string ledgerStateFailed: zh ? "失败" : "Failed"
    readonly property string ledgerStateDismissed: zh ? "已忽略" : "Dismissed"
    readonly property string ledgerStateStale: zh ? "已过期" : "Stale"
    readonly property string ledgerStateUnknown: zh ? "状态未知" : "Status unavailable"
    readonly property string ledgerSourceWeChat: zh ? "微信" : "WeChat"
    readonly property string ledgerSourceFeishu: zh ? "飞书" : "Feishu"
    readonly property string ledgerSourceEmail: zh ? "邮件" : "Email"
    readonly property string ledgerSourceProactive: zh ? "主动建议" : "Proactive"
    readonly property string ledgerSourceTask: zh ? "桌面任务" : "Desktop"
    readonly property string ledgerSourceVoice: zh ? "语音任务" : "Voice"
    readonly property string ledgerSourceAgent: zh ? "助手" : "Agent"
    readonly property string ledgerViewDetail: zh ? "查看详情" : "View details"
    readonly property string ledgerViewProgress: zh ? "查看进度" : "View progress"
    readonly property string ledgerBack: zh ? "返回台账" : "Ledger"
    readonly property string ledgerFilterEmpty: zh ? "当前分类下暂无记录。" : "No items in this category."

    function ledgerCountLabel(count) {
        if (zh)
            return count + " 项"
        return count === 1 ? "1 item" : (count + " items")
    }

    function formatLedgerTime(ms) {
        if (!ms || ms <= 0)
            return ""
        const d = new Date(ms)
        const hh = d.getHours() < 10 ? ("0" + d.getHours()) : ("" + d.getHours())
        const mm = d.getMinutes() < 10 ? ("0" + d.getMinutes()) : ("" + d.getMinutes())
        if (zh)
            return (d.getMonth() + 1) + "月" + d.getDate() + "日 " + hh + ":" + mm
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return months[d.getMonth()] + " " + d.getDate() + ", " + hh + ":" + mm
    }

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
