import QtQuick

// Design tokens ported from edge-front2 (`lib/theme/`): AppColors,
// AppSpacing and AppTheme's type ramp, plus the handful of radii and
// chrome dimensions the shared widgets actually use.
//
// Rules of the house, same as upstream:
//  - pages read `theme.colors.*` / `theme.type.*` / `theme.spacing.*`
//    instead of hardcoding hex values or pixel sizes;
//  - a value that only one widget invents stays in that widget; a value
//    reused by two pages belongs here.
//
// One instance is created in main.cpp and exposed to QML as the `theme`
// context property (a QML singleton is not used: qmlcachegen-compiled code
// in the same module resolved the singleton to its type and every token read
// was undefined on the device).
//
// These are constants, not a theme switcher: the kiosk has one dark
// palette. Sizes are logical pixels at the panel's 1240 x 1080 landscape
// (AppShell.qml rotates the 1080 x 1240 window), which is the design
// width edge-front2 lays out at too.
QtObject {
    id: root

    // Fonts ------------------------------------------------------------------
    // Same primary family and fallback chain as edge-front2's AppTheme:
    // Noto Sans CJK SC carries the CJK copy, DejaVu Sans supplies the
    // geometric shapes Noto CJK lacks, Kannada covers the one non-CJK
    // script the minimal image ships, and the emoji family is last so it
    // only catches codepoints the fonts ahead of it miss. main.cpp asks
    // for the same list at the QFont level.
    readonly property string fontFamily: "Noto Sans CJK SC"
    readonly property var fontFallbacks: [
        "DejaVu Sans",
        "Noto Sans Kannada",
        "Noto Color Emoji"
    ]

    // Surfaces, borders, text, accents and semantic colours ------------------
    readonly property QtObject colors: QtObject {
        // Surfaces
        readonly property color background: "#010301"
        readonly property color card: "#10191B"
        readonly property color surfaceTag: "#0D3547"

        // Borders
        readonly property color border: "#1F2937"
        readonly property color borderStrong: "#374151"
        readonly property color borderFaint: "#14FFFFFF"
        readonly property color borderSubtle: "#21FFFFFF"
        readonly property color borderCard: "#33CFCFCF"

        // Text
        readonly property color text: "#FFFFFF"
        readonly property color textMuted: "#99FFFFFF"

        // Accent / brand
        readonly property color accent: "#009EB7"
        readonly property color accentDim: "#8A009EB7"
        readonly property color attention: "#B75A3B"
        readonly property color accentHairline: "#5A009EB7"

        // Away mode
        readonly property color awayBackground: "#000000"

        // Calendar / agenda
        readonly property color calendarAxis: "#757B8C"
        readonly property color eventGreen: "#30E0A1"
        readonly property color eventBlue: "#246CF9"
        readonly property color eventPurple: "#A276FF"
        readonly property color eventRed: attention

        // Global prompt overlay
        readonly property color promptInfo: accent
        readonly property color promptApprove: attention
        readonly property color promptBadge: "#F5A623"

        // Pills
        readonly property color pillNeutral: "#2E2E2E"
        readonly property color pillScrim: "#57000000"

        // Factory light test swatches (front2's red/green/blue bead buttons).
        readonly property color lightRed: "#E53935"
        readonly property color lightGreen: "#43A047"
        readonly property color lightBlue: "#1E88E5"

        // Semantic status. `warningText` is what edge-front2 uses for
        // weak-but-connected; `warningStrong` is Flutter's Colors.orange
        // for the >= 1000 ms cloud tier; `warning` is a dot-sized amber.
        readonly property color ok: "#10B981"
        readonly property color err: attention
        readonly property color neutral: "#6B7280"
        readonly property color warning: "#F5A623"
        readonly property color warningStrong: "#FF9800"
        readonly property color warningText: "#FDE68A"
        readonly property color warningBg: "#2A1F05"
        readonly property color warningBorder: "#7C5A00"

        readonly property color okPillBg: "#0F2A1A"
        readonly property color okPillText: "#6EE7B7"
        readonly property color errPillBg: "#3B1D1D"
        readonly property color errPillText: "#FCA5A5"

        // Composite surfaces used by the shared widgets
        readonly property color glowTabSurface: "#AA122229"
        readonly property color devicePillTop: "#4D1A1A1A"
        readonly property color devicePillBottom: "#660D0D0D"
        readonly property color arcGlowBackground: "#05090B"

        // VioLoop-Box-UI dark device-appearance palette (shared by TaskStagePage
        // and CommitmentPage — mirrors ui/helpers/device-appearance.css).
        readonly property color stageSurface: "#090D0E"
        readonly property color stagePanel: "#101718"
        readonly property color stageCard: "#0B1012"
        readonly property color stagePaper: "#F0F3F1"
        readonly property color stageMuted: "#ADB9BE"
        readonly property color stageRule: "#2D3738"
        readonly property color stageWorking: "#7AD7E8"
        readonly property color stageReady: "#95DECA"
        readonly property color stageAttention: "#E7BD7D"
        readonly property color stageError: "#EFA38E"
        readonly property color stageSourceBg: "#0D212A"
        readonly property color stageSourceText: "#77CDDF"
        readonly property color stageChipWorking: "#11262C"
        readonly property color stageChipReady: "#102721"
        readonly property color stageChipAttention: "#282218"
        readonly property color stageChipError: "#2C211A"
        readonly property color stageChipMuted: "#1B2022"
        readonly property color stagePayloadStart: "#12262A"
        readonly property color stagePayloadEnd: "#101A1C"
    }

    // Spacing ----------------------------------------------------------------
    // edge-front2's AppSpacing. The chrome constants below are the literal
    // paddings its AppStatusHeader and ScreenChrome apply.
    readonly property QtObject spacing: QtObject {
        readonly property int xs: 4
        readonly property int sm: 8
        readonly property int md: 16
        readonly property int lg: 24
        readonly property int xl: 32
        readonly property int xxl: 64

        // AppStatusHeader: EdgeInsets.fromLTRB(40, 24, 40, 20), 112 high.
        readonly property int headerHorizontal: 40
        readonly property int headerTop: 24
        readonly property int headerBottom: 20
        readonly property int headerHeight: 112
        // Gap between status glyphs in AppStatusHeader's icon cluster.
        readonly property int statusIconGap: 44

        // ScreenChrome: EdgeInsets.fromLTRB(xl, xl, xl, 0).
        readonly property int screenHorizontal: 32
        readonly property int screenTop: 32
    }

    // Radii ------------------------------------------------------------------
    readonly property QtObject radii: QtObject {
        readonly property int pill: 999
        readonly property int card: 16
        readonly property int button: 12
        readonly property int carousel: 42
        readonly property int taskCard: 20
        readonly property int devicePill: 26
        readonly property int glowTab: 26
        readonly property int datePill: 34
        readonly property int cornerTag: 20
    }

    // Type ramp --------------------------------------------------------------
    // Copied role-for-role from edge-front2's AppTheme.textTheme (home's
    // literal design-pixel sizes) plus the small roles shared pages use.
    // `font` values, so `font: theme.type.titleLarge` is all a Text needs.
    readonly property QtObject type: QtObject {
        // Home's large clock (13:40). Seconds use `clockSeconds`.
        readonly property font displayLarge: Qt.font({
            family: root.fontFamily,
            pixelSize: 160,
            weight: 700,
            letterSpacing: 2
        })
        readonly property font clockSeconds: Qt.font({
            family: root.fontFamily,
            pixelSize: 80,
            weight: 400
        })
        readonly property font clockPeriod: Qt.font({
            family: root.fontFamily,
            pixelSize: 32,
            weight: 400
        })

        // Task card titles: `large` is a scheduled task, the smaller role
        // is the suggestion card.
        readonly property font headlineLarge: Qt.font({
            family: root.fontFamily,
            pixelSize: 40,
            weight: 800
        })
        readonly property font headlineMedium: Qt.font({
            family: root.fontFamily,
            pixelSize: 36,
            weight: 700
        })
        readonly property font headlineSmall: Qt.font({
            family: root.fontFamily,
            pixelSize: 32,
            weight: 700
        })

        // Device pill, corner tag, voice CTA.
        readonly property font titleLarge: Qt.font({
            family: root.fontFamily,
            pixelSize: 28,
            weight: 500,
            letterSpacing: 1
        })
        readonly property font labelLarge: Qt.font({
            family: root.fontFamily,
            pixelSize: 24,
            weight: 600,
            letterSpacing: 1
        })
        readonly property font bodyLarge: Qt.font({
            family: root.fontFamily,
            pixelSize: 24,
            weight: 400
        })

        // Shared-content roles (test / debug / version pages in front2 render
        // these at 2x / 4x through Flutter's textScaler; here they are the
        // base sizes until those pages are reworked).
        readonly property font displaySmall: Qt.font({
            family: root.fontFamily,
            pixelSize: 40,
            weight: 600,
            letterSpacing: 1.6
        })
        readonly property font titleMedium: Qt.font({
            family: root.fontFamily,
            pixelSize: 18,
            weight: 600,
            letterSpacing: 0.7
        })
        readonly property font bodyMedium: Qt.font({
            family: root.fontFamily,
            pixelSize: 18,
            weight: 400
        })
        readonly property font bodySmall: Qt.font({
            family: root.fontFamily,
            pixelSize: 16,
            weight: 400
        })
        readonly property font labelMedium: Qt.font({
            family: root.fontFamily,
            pixelSize: 14,
            weight: 500
        })

        // Dev/test/debug pages run at front2's 2x text scale (DevScaffold's
        // _textScale): displaySmall 40 -> 80, titleMedium 18 -> 36,
        // bodyMedium 18 -> 36, bodySmall 16 -> 32, labelLarge 24 -> 48.
        // Keeping them here, rather than multiplying in every page, is what
        // keeps the dev tooling on one scale.
        readonly property font devTitle: Qt.font({
            family: root.fontFamily,
            pixelSize: 80,
            weight: 600,
            letterSpacing: 1.6
        })
        readonly property font devBody: Qt.font({
            family: root.fontFamily,
            pixelSize: 36,
            weight: 400
        })
        readonly property font devCaption: Qt.font({
            family: root.fontFamily,
            pixelSize: 36,
            weight: 600,
            letterSpacing: 0.7
        })
        readonly property font devBodySmall: Qt.font({
            family: root.fontFamily,
            pixelSize: 32,
            weight: 400
        })
        readonly property font devLabel: Qt.font({
            family: root.fontFamily,
            pixelSize: 48,
            weight: 600,
            letterSpacing: 1
        })

        // GlowTab's label: 32 / w900 / 0.64.
        readonly property font glowTabLabel: Qt.font({
            family: root.fontFamily,
            pixelSize: 32,
            weight: 900,
            letterSpacing: 0.64
        })

        // DejaVu Sans Mono rather than "monospace": on the kiosk the
        // generic family resolves to a CJK mono whose charset skips the
        // geometric glyphs (▮ ▯) the signal bars need.
        readonly property font mono: Qt.font({
            family: "DejaVu Sans Mono",
            families: ["DejaVu Sans Mono", root.fontFamily, "Noto Sans Kannada"],
            pixelSize: 16,
            weight: 400
        })
        readonly property font monoSmall: Qt.font({
            family: "DejaVu Sans Mono",
            families: ["DejaVu Sans Mono", root.fontFamily, "Noto Sans Kannada"],
            pixelSize: 13,
            weight: 400
        })
    }
}
