//@ pragma IconTheme Papirus-Dark

import Quickshell
import "modules/launcher"
import "modules/topbar"
import "modules/wallpaper"
import "modules/screenshot"
import "modules/lock"
import "modules/island"
import "modules/osd"
import "modules/power"
import "modules/widgets"
import "modules/settings"
import "modules/imv"
import "modules/localsend"

ShellRoot {
    WallpaperBackground {}
    CalendarWidget {}
    TopBar {}
    DynamicIsland {}
    OsdHost {}
    BatteryHost {}
    LauncherWindow {}
    WallpaperPicker {}
    ScreenshotHost {}
    ImageViewer {}
    LocalSendWindow {}
    SettingsWindow {}
    LockHost {}
}
