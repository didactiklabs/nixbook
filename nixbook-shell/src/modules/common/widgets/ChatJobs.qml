pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The commands DAI left running in the background (AiChatSession.jobs): what
 * each is, since when, and its Stop. In the chat window and in DAI's bubble,
 * each in its own colours.
 */
Rectangle {
    id: root
    property var chat: null
    property color fg: Appearance.colors.colOnLayer2
    property color accent: Appearance.colors.colPrimary
    property string fontFamily: Appearance.font.family.main
    readonly property var jobs: root.chat?.jobs ?? []
    property real now: Date.now()

    visible: root.jobs.length > 0
    implicitHeight: column.implicitHeight + 12
    radius: Appearance.rounding.small
    color: Appearance.colors.colLayer2
    onJobsChanged: root.now = Date.now()
    Timer {
        interval: 15000
        repeat: true
        running: root.visible && ObjectUtils.shown(root)
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }
    function since(started) {
        const minutes = Math.floor(Math.max(0, root.now - started) / 60000);
        if (started <= 0 || minutes < 1) return Translation.tr("just started");
        return minutes < 60 ? Translation.tr("%1 min").arg(minutes)
            : `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, "0")}`;
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: 6
        spacing: 2
        Repeater {
            model: ScriptModel {
                values: root.jobs
                objectProp: "id"
            }
            RowLayout {
                id: jobRow
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: "hourglass_top"
                    iconSize: Appearance.font.pixelSize.normal
                    color: root.fg
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: jobRow.modelData.what
                    font.family: root.fontFamily
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: root.fg
                }
                StyledText {
                    text: root.since(jobRow.modelData.started)
                    font.family: root.fontFamily
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: root.fg
                    opacity: 0.7
                }
                DialogButton {
                    implicitHeight: 28
                    buttonText: Translation.tr("Stop")
                    colEnabled: root.accent
                    onClicked: root.chat?.stopJob(jobRow.modelData.id)
                }
            }
        }
    }
}
