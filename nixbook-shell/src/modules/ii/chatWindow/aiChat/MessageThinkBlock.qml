pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

/**
 * What DAI thought and did for an answer, on one line ("3 steps · mail,
 * screenshot"); a click shows each step with its reply. The thinking and tool
 * calls in a row are one block (StringUtils.mergeThinking: `parts`).
 */
ColumnLayout {
    id: root
    property bool renderMarkdown: true
    property bool enableMouseSelection: false
    property var parts: []
    property var messageData: null
    property bool completed: false
    property bool collapsed: true

    readonly property var summary: DaiSteps.summary(root.parts)

    spacing: 4

    Item {
        Layout.fillWidth: true
        implicitHeight: header.height
        Rectangle {
            id: header
            x: 4
            width: Math.min(parent.width - 8, headerRow.implicitWidth + 16)
            height: headerRow.implicitHeight + 8
            radius: Appearance.rounding.full
            color: headerMouse.containsMouse ? Appearance.colors.colLayer2Hover : "transparent"
            RowLayout {
                id: headerRow
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 10
                spacing: 4
                MaterialSymbol {
                    text: root.collapsed ? "chevron_right" : "keyboard_arrow_down"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: [root.summary.steps === 0 ? Translation.tr("Thought")
                            : root.summary.steps === 1 ? Translation.tr("1 step") : Translation.tr("%1 steps").arg(root.summary.steps),
                        root.summary.names.join(", ")].filter(s => s.length > 0).join(" · ")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
            MouseArea {
                id: headerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.collapsed = !root.collapsed
            }
        }
    }

    // Built once looked at: a turn can hold dozens of steps.
    Loader {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        active: !root.collapsed
        visible: active
        sourceComponent: Rectangle {
            implicitHeight: partsColumn.implicitHeight + 12
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            ColumnLayout {
                id: partsColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                spacing: 6
                Repeater {
                    model: root.parts.length
                    MessageTextBlock {
                        required property int index
                        Layout.fillWidth: true
                        enableMouseSelection: root.enableMouseSelection
                        renderMarkdown: root.renderMarkdown
                        segmentContent: String(root.parts[index] ?? "").trim()
                        forceDisableChunkSplitting: true
                        textColor: Appearance.colors.colOnLayer2
                        fontSize: Appearance.font.pixelSize.smaller
                    }
                }
            }
        }
    }
}
