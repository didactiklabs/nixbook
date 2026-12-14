import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Click: Do not disturb on (until turned off) or off. Its menu (right click,
// the arrow when wide): for how long (DndDialog).
QuickToggleModel {
    name: Translation.tr("Notifications")
    statusText: toggled ? Translation.tr("Show")
        : Notifications.silentUntil > 0 ? Translation.tr("Silent until %1").arg(Notifications.silentEndText())
        : Translation.tr("Silent")
    toggled: !Notifications.silent
    icon: toggled ? "notifications_active" : "notifications_paused"

    mainAction: () => {
        Notifications.silent = !Notifications.silent;
    }
    hasMenu: true

    tooltipText: Translation.tr("Show notifications | Right-click: Do not disturb for a while")
}
