import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// Do not disturb for how long (DndChoices): opened by the notification
// centre's button and the quick toggle's menu. Its height follows what it
// holds (romaji under Japanese adds a line to each row).
WindowDialog {
    id: root
    backgroundHeight: body.implicitHeight + Appearance.rounding.large * 2

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: 16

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
            text: Notifications.dndStatusText()
        }

        DndChoices {
            Layout.fillWidth: true
            colBackground: Appearance.colors.colLayer3
            colBackgroundHover: Appearance.colors.colLayer3Hover
            colRipple: Appearance.colors.colLayer3Active
            onChosen: root.dismiss()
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
}
