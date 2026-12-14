import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// Do not disturb for how long (Notifications.silentFor): opened by the
// notification centre's button, the bell and the quick toggle's menu.
WindowDialog {
    id: root
    backgroundHeight: 450

    // minutes: 0 = until turned off, -1 = until morning.
    readonly property var choices: [
        { minutes: 30, icon: "timer", text: Translation.tr("For 30 minutes") },
        { minutes: 60, icon: "timer", text: Translation.tr("For 1 hour") },
        { minutes: 120, icon: "timer", text: Translation.tr("For 2 hours") },
        { minutes: 240, icon: "timer", text: Translation.tr("For 4 hours") },
        { minutes: -1, icon: "bedtime", text: Translation.tr("Until tomorrow morning") },
        { minutes: 0, icon: "all_inclusive", text: Translation.tr("Until I turn it off") },
    ]

    function choose(minutes) {
        if (minutes < 0) Notifications.silentUntilTime(Notifications.nextMorning());
        else Notifications.silentFor(minutes);
        root.dismiss();
    }

    WindowDialogTitle {
        text: Translation.tr("Do not disturb")
    }
    WindowDialogSeparator {
        Layout.topMargin: -22
        Layout.leftMargin: 0
        Layout.rightMargin: 0
    }

    WindowDialogParagraph {
        Layout.fillWidth: true
        text: !Notifications.silent ? Translation.tr("Notifications pop up as usual. Silence them for:")
            : Notifications.silentUntil > 0 ? Translation.tr("On until %1.").arg(Notifications.silentEndText())
            : Translation.tr("On until you turn it off.")
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: root.choices
            RippleButtonWithIcon {
                required property var modelData
                Layout.fillWidth: true
                materialIcon: modelData.icon
                mainText: modelData.text
                colBackground: Appearance.colors.colLayer3
                colBackgroundHover: Appearance.colors.colLayer3Hover
                colRipple: Appearance.colors.colLayer3Active
                toggled: modelData.minutes === 0 && Notifications.silent && Notifications.silentUntil <= 0
                onClicked: root.choose(modelData.minutes)
            }
        }
    }

    WindowDialogButtonRow {
        Layout.fillWidth: true

        Item {
            Layout.fillWidth: true
        }

        DialogButton {
            visible: Notifications.silent
            buttonText: Translation.tr("Turn off")
            onClicked: {
                Notifications.silent = false;
                root.dismiss();
            }
        }
        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: root.dismiss()
        }
    }
}
