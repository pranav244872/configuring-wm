pragma Singleton
import QtQuick

QtObject {
    id: root

    // macOS Tahoe dark frosted glass with restrained matugen accent + subtle surface tint.
    readonly property string fontFamily:  "SF Pro Text"
    readonly property string fontDisplay: "SF Pro Display"

    // Unified Quickintosh / macOS Tahoe motion tokens.
    readonly property var spatialCurve:       [0.38, 1.21, 0.22, 1, 1, 1]
    readonly property var effectsCurve:       [0.34, 0.8, 0.34, 1, 1, 1]
    readonly property int spatialDuration:    360
    readonly property int panelOpenDuration:  260
    readonly property int panelCloseDuration: 200
    readonly property int fadeDuration:       160

    function blend(base, tint, amount) {
        return Qt.rgba(
            base.r * (1 - amount) + tint.r * amount,
            base.g * (1 - amount) + tint.g * amount,
            base.b * (1 - amount) + tint.b * amount,
            base.a
        );
    }

    readonly property color _baseDark: Qt.rgba(22/255, 24/255, 30/255, 0.54)

    readonly property color panelBg:         blend(_baseDark, ColorScheme.darkTint, 0.16)
    readonly property color glassRimTop:     Qt.rgba(1, 1, 1, 0.28)
    readonly property color glassRimBottom:  Qt.rgba(1, 1, 1, 0.07)
    readonly property color panelBorder:     Qt.rgba(1, 1, 1, 0.12)
    readonly property color panelHighlight:  Qt.rgba(1, 1, 1, 0.16)
    readonly property color divider:         Qt.rgba(1, 1, 1, 0.10)

    readonly property color tileBg:          Qt.rgba(1, 1, 1, 0.085)
    readonly property color tileLitBg:       "#F5F5F7"
    readonly property color tileLitInk:      "#141416"
    readonly property color tileHoverBg:     Qt.rgba(1, 1, 1, 0.13)
    readonly property color tileBorder:      Qt.rgba(1, 1, 1, 0.08)
    readonly property color hoverBg:         Qt.rgba(1, 1, 1, 0.11)
    readonly property color hoverBgStrong:   Qt.rgba(1, 1, 1, 0.16)
    readonly property color pillInactiveBg:  Qt.rgba(1, 1, 1, 0.14)
    readonly property color badgeBg:         Qt.rgba(1, 1, 1, 0.11)
    readonly property color inputBg:         Qt.rgba(0, 0, 0, 0.34)

    // Strictly neutral macOS text inside dark containers (not matugen text roles).
    readonly property color textPrimary:     "#F5F5F7"
    readonly property color textSecondary:   "#B4B4BC"
    readonly property color textTertiary:    "#8E8E93"

    // Accent & readable foreground come from matugen primary / on_primary.
    readonly property color accent:          ColorScheme.darkAccent
    readonly property color accentInk:       ColorScheme.darkOnAccent
    readonly property color accentHover:     Qt.lighter(accent, 1.08)
    readonly property color rowSelectedBg:   Qt.rgba(accent.r, accent.g, accent.b, 0.24)
    readonly property color rowSelectedRing: Qt.rgba(accent.r, accent.g, accent.b, 0.42)
    readonly property color pressedAccentBg: Qt.rgba(accent.r, accent.g, accent.b, 0.22)

    // Semantic macOS Tahoe system colors.
    readonly property color indigo:          "#5E5CE6"
    readonly property color amber:           "#FF9F0A"
    readonly property color critical:        "#FF453A"

    readonly property color sliderTrack:       Qt.rgba(1, 1, 1, 0.22)
    readonly property color sliderTrackBorder: Qt.rgba(1, 1, 1, 0.10)
    readonly property color sliderFill:        "#F5F5F7"

    // Transparent Top Bar adapts only text/icon ink per zone (left / center / right) à la Quickintosh.
    readonly property bool topLeftIsLight:   ColorScheme.topLeftIsLight
    readonly property bool topCenterIsLight: ColorScheme.topCenterIsLight
    readonly property bool topRightIsLight:  ColorScheme.topRightIsLight

    readonly property color topLeftInk:            topLeftIsLight   ? "#17171a" : "#fafafa"
    readonly property color topLeftCapsule:        topLeftIsLight   ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.22)

    readonly property color topCenterInk:          topCenterIsLight ? "#17171a" : "#fafafa"
    readonly property color topCenterInkMuted:     topCenterIsLight ? Qt.rgba(23/255, 23/255, 26/255, 0.56) : Qt.rgba(250/255, 250/255, 250/255, 0.56)
    readonly property color topCenterPillIdle:     topCenterIsLight ? Qt.rgba(0, 0, 0, 0.07) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color topCenterPillOcc:      topCenterIsLight ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(1, 1, 1, 0.16)
    readonly property color topCenterPillHover:    topCenterIsLight ? Qt.rgba(0, 0, 0, 0.24) : Qt.rgba(1, 1, 1, 0.28)
    readonly property color topCenterPillActive:   topCenterIsLight ? "#17171a" : "#fafafa"
    readonly property color topCenterPillActiveInk: topCenterIsLight ? "#fafafa" : "#141416"

    readonly property color topRightInk:           topRightIsLight  ? "#17171a" : "#fafafa"
    readonly property color topRightInkMuted:      topRightIsLight  ? Qt.rgba(23/255, 23/255, 26/255, 0.56) : Qt.rgba(250/255, 250/255, 250/255, 0.56)
    readonly property color topRightCapsule:       topRightIsLight  ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.22)

    // Night Light stays semantically amber regardless of wallpaper accent.
    readonly property color nightBg:     Qt.rgba(255/255, 159/255, 10/255, 0.22)
    readonly property color nightBorder: Qt.rgba(255/255, 159/255, 10/255, 0.50)
    readonly property color nightInk:    "#FFB340"
    readonly property color nightSubInk: "#FFD08A"

    readonly property color kbdBg:           Qt.rgba(1, 1, 1, 0.08)
    readonly property color kbdBorder:       Qt.rgba(1, 1, 1, 0.15)
    readonly property color shadowColor:     Qt.rgba(0, 0, 0, 0.48)

    readonly property int panelWidth:        620
    readonly property int panelRadius:       24
    readonly property int headerHeight:      62
    readonly property int rowHeight:         48
    readonly property int rowRadius:         12
    readonly property int rowSpacing:        2
    readonly property int maxVisibleRows:    7
    readonly property int footerHeight:      32
}
