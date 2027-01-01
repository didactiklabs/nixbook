import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A dialog of the right panel around controls the bar's popups have too (VPN,
 * phone, updates): a title, them, Done. As tall as they are, scrolling past
 * what the panel has.
 */
WindowDialog {
    id: root
    property string title
    default property alias controls: holder.data
    readonly property real room: root.height - 48 - frame.around
    backgroundHeight: frame.around + Math.min(root.room, holder.implicitHeight)

    Item {
        id: frame
        // All but the controls: the margins, the title, the buttons.
        readonly property real around: Appearance.rounding.large * 2 + titleText.implicitHeight + buttons.implicitHeight + 24
        Layout.fillWidth: true
        Layout.fillHeight: true

        WindowDialogTitle {
            id: titleText
            anchors { left: parent.left; right: parent.right; top: parent.top }
            text: root.title
        }
        StyledFlickable {
            anchors { left: parent.left; right: parent.right; top: titleText.bottom; bottom: buttons.top; topMargin: 12; bottomMargin: 12 }
            contentHeight: holder.implicitHeight
            clip: true
            ColumnLayout {
                id: holder
                width: parent.width
            }
        }
        WindowDialogButtonRow {
            id: buttons
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            Item { Layout.fillWidth: true }
            DialogButton {
                buttonText: Translation.tr("Done")
                onClicked: root.dismiss()
            }
        }
    }
}
