import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// Do not disturb for how long: the rows of the right panel's DndDialog and
// of the bell's menu in the bar. `chosen` once one was clicked.
ColumnLayout {
    id: root
    signal chosen()
    property color colBackground: Appearance.colors.colLayer2
    property color colBackgroundHover: Appearance.colors.colLayer2Hover
    property color colRipple: Appearance.colors.colLayer2Active
    spacing: 4

    // minutes: 0 = until turned off, -1 = until morning (Notifications.silentChoice).
    readonly property var choices: [
        { minutes: 30, icon: "timer", text: Translation.tr("For 30 minutes") },
        { minutes: 60, icon: "timer", text: Translation.tr("For 1 hour") },
        { minutes: 120, icon: "timer", text: Translation.tr("For 2 hours") },
        { minutes: 240, icon: "timer", text: Translation.tr("For 4 hours") },
        { minutes: -1, icon: "bedtime", text: Translation.tr("Until tomorrow morning") },
        { minutes: 0, icon: "all_inclusive", text: Translation.tr("Until I turn it off") },
    ]

    Repeater {
        model: root.choices
        RippleButtonWithIcon {
            required property var modelData
            Layout.fillWidth: true
            materialIcon: modelData.icon
            mainText: modelData.text
            colBackground: root.colBackground
            colBackgroundHover: root.colBackgroundHover
            colRipple: root.colRipple
            toggled: modelData.minutes === 0 && Notifications.silent && Notifications.silentUntil <= 0
            onClicked: {
                Notifications.silentChoice(modelData.minutes);
                root.chosen();
            }
        }
    }
}
