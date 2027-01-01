pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

/**
 * The system's updates: what is deployed and what is new, check, install now
 * or for the next restart, the log (UpdateState). In the bar's popup and in
 * the right panel's dialog.
 */
ColumnLayout {
    id: root
    spacing: 10
    readonly property bool failed: failureCard.visible
    // The popup's width (0: as wide as what it is in). A zero-height row sets
    // it: a ColumnLayout works out its own implicitWidth.
    property real panelWidth: 0
    Item {
        Layout.minimumWidth: root.panelWidth
        implicitHeight: 0
    }

    StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: UpdateState.needsAction && !UpdateState.checking && !UpdateState.updating
            ? Appearance.m3colors.m3error
            : Appearance.colors.colOnLayer1
        text: UpdateState.updating ? (UpdateState.runMode === "boot" ? Translation.tr("Installing the update for the next restart...") : Translation.tr("Updating system..."))
            : UpdateState.checking ? Translation.tr("Checking for updates...")
            : UpdateState.stagedLatest
                ? Translation.tr("%1 is installed: it applies at the next restart").arg(root.shortRev(UpdateState.stagedRev))
            : UpdateState.updateAvailable
                ? Translation.tr("Update available: %1 \u2192 %2").arg(root.shortRev(UpdateState.localRev)).arg(root.shortRev(UpdateState.remoteRev))
                : Translation.tr("System up to date (%1)").arg(root.shortRev(UpdateState.localRev))
    }

    // When the last check ran, so a check that finds nothing new
    // still visibly did something, and why it failed if it did.
    StyledText {
        Layout.fillWidth: true
        visible: !UpdateState.checking && UpdateState.lastCheckTime !== ""
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: UpdateState.checkError !== "" ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
        text: UpdateState.checkError !== ""
            ? Translation.tr("Last check failed at %1: %2").arg(UpdateState.lastCheckTime).arg(UpdateState.checkError)
            : Translation.tr("Last checked at %1").arg(UpdateState.lastCheckTime)
    }

    // What the hover card used to say: the branch deployed and how the
    // last update ended.
    StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: UpdateState.lastResult === "failed" ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
        text: Translation.tr("Deployed") + ": " + root.shortRev(UpdateState.localRev)
            + (UpdateState.localBranch !== "Unknown" ? " (" + UpdateState.localBranch + ")" : "")
            + (UpdateState.lastResult === "" ? ""
                : " · " + Translation.tr("Last update") + ": "
                  + (UpdateState.lastResult === "failed" ? Translation.tr("Failed")
                     : UpdateState.runMode === "boot" ? Translation.tr("Installed for the next restart")
                     : Translation.tr("Succeeded"))
                  + (UpdateState.lastRunTime !== "" ? " — " + UpdateState.lastRunTime : ""))
    }

    StyledText {
        Layout.fillWidth: true
        visible: UpdateState.localDirty
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
        text: Translation.tr("Deployed from a local tree with uncommitted changes.")
    }

    StyledText {
        Layout.fillWidth: true
        visible: UpdateState.autoEnabled && UpdateState.needsAction && !UpdateState.updating
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
        text: UpdateState.autoWaiting !== ""
            ? Translation.tr("Automatic update: %1").arg(UpdateState.autoWaiting)
            : Translation.tr("Automatic update: starting")
    }

    GridLayout {
        Layout.fillWidth: true
        // One under the other in the right panel.
        columns: root.width < 400 ? 1 : 4
        rowSpacing: 8
        columnSpacing: 8

        RippleButtonWithIcon {
            Layout.fillWidth: true
            buttonRadius: Appearance.rounding.normal
            materialIcon: "sync"
            mainText: UpdateState.checking ? Translation.tr("Checking...") : Translation.tr("Check")
            enabled: !UpdateState.checking && !UpdateState.updating
            onClicked: UpdateState.checkUpdate()
        }

        RippleButtonWithIcon {
            Layout.fillWidth: true
            enabled: !UpdateState.updating && !UpdateState.checking
            buttonRadius: Appearance.rounding.normal
            materialIcon: "deployed_code_update"
            mainText: UpdateState.updating ? Translation.tr("Updating...")
                : UpdateState.stagedLatest ? Translation.tr("Apply now")
                : UpdateState.updateAvailable ? Translation.tr("Execute") : Translation.tr("Update anyway")
            onClicked: UpdateState.startUpdate(false)
        }

        // Installed for the next restart only: nothing running changes.
        RippleButtonWithIcon {
            Layout.fillWidth: true
            visible: UpdateState.needsAction && !UpdateState.updating
            buttonRadius: Appearance.rounding.normal
            materialIcon: "restart_alt"
            mainText: Translation.tr("Next restart")
            onClicked: UpdateState.startUpdate(true)
            StyledToolTip {
                text: Translation.tr("Install it now, applied at the next restart: nothing running changes")
            }
        }

        RippleButtonWithIcon {
            Layout.fillWidth: true
            buttonRadius: Appearance.rounding.normal
            materialIcon: "terminal"
            mainText: Translation.tr("Logs")
            onClicked: UpdateState.openLogs()
        }
    }

    // The running update's latest log line (the whole log: Logs).
    // No preferred width: a long line elides instead of widening the panel.
    StyledText {
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        visible: UpdateState.updating && UpdateState.step !== ""
        elide: Text.ElideRight
        font.family: Appearance.font.family.monospace
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
        text: UpdateState.step
    }

    StyledText {
        Layout.fillWidth: true
        visible: UpdateState.changelogText !== ""
        text: Translation.tr("Changelog")
        color: Appearance.colors.colOnLayer2
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 120
        visible: UpdateState.changelogText !== ""
        clip: true
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer1

        Flickable {
            id: changelogFlickable
            anchors.fill: parent
            anchors.margins: 8
            contentWidth: width
            contentHeight: changelogLabel.paintedHeight
            clip: true

            StyledText {
                id: changelogLabel
                width: parent.width
                text: UpdateState.changelogText
                color: Appearance.colors.colOnLayer1
                wrapMode: Text.Wrap
            }
        }
    }

    // The last run failed: its log, selectable, with a copy button.
    LogView {
        id: failureCard
        visible: UpdateState.lastResult === "failed" && !UpdateState.updating
        title: UpdateState.lastRunTime !== ""
            ? Translation.tr("Last update failed (%1)").arg(UpdateState.lastRunTime)
            : Translation.tr("Last update failed")
        titleColor: Appearance.m3colors.m3error
        log: UpdateState.lastRunLog
    }

    function shortRev(rev) {
        return rev === "Unknown" ? Translation.tr("unknown") : rev.slice(0, 7)
    }

    // Selectable log text (drag to select) + Copy (the selection, else all).
    component LogView: ColumnLayout {
        id: logView
        property string title
        property color titleColor: Appearance.colors.colOnLayer2
        property string log
        property string placeholder: ""
        Layout.fillWidth: true
        spacing: 6

        // Show the end (where the error is), unless text is being selected.
        function toEnd() {
            if (logArea.selectedText !== "") return
            const f = logScroll.contentItem
            f.contentY = Math.max(0, f.contentHeight - f.height)
        }
        onVisibleChanged: if (visible) Qt.callLater(toEnd)

        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: logView.title
                color: logView.titleColor
            }
            RippleButtonWithIcon {
                buttonRadius: Appearance.rounding.normal
                materialIcon: "content_copy"
                mainText: logArea.selectedText !== "" ? Translation.tr("Copy selection") : Translation.tr("Copy log")
                enabled: logView.log !== ""
                onClicked: {
                    Clipboard.copy(logArea.selectedText !== "" ? logArea.selectedText : logView.log, ok => {
                        Quickshell.execDetached(["notify-send", Translation.tr("Updates"), ok ? Translation.tr("Log copied to the clipboard") : Translation.tr("Couldn't copy the log"), "-a", "Shell"])
                    })
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 280
            clip: true
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer1

            ScrollView {
                id: logScroll
                anchors.fill: parent
                anchors.margins: 4
                StyledTextArea {
                    id: logArea
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    background: null
                    color: Appearance.colors.colOnLayer1
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    text: logView.log
                    placeholderText: logView.placeholder
                    onImplicitHeightChanged: Qt.callLater(logView.toEnd)
                }
            }
        }
    }
}
