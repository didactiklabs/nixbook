pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services

// A picture in a chat message: an answer's line ![alt](/path.png) (DAI's
// make_image drawings, a screenshot, a file of yours), or the picture you
// attached. At the panel's width (480 px high at most), never upscaled; a
// click opens it, the buttons over it open, copy or save it to
// ~/Pictures/DAI. Local files only: StringUtils.splitImageLines makes these
// blocks of local paths alone, a picture on the web stays a link.
Item {
    id: root

    property string path: ""
    property string alt: ""
    readonly property real maxHeight: 480
    readonly property string localPath: {
        const p = root.path.replace(/^file:\/\//, "");
        return p.startsWith("~/") ? FileUtils.trimFileProtocol(Directories.home) + p.slice(1) : p;
    }
    readonly property real dpr: Math.max(1, Screen.devicePixelRatio || 1)
    readonly property bool failed: picture.status === Image.Error
    // The picture's own size in logical pixels, fitted to the width and
    // the height cap.
    readonly property real naturalWidth: picture.implicitWidth / root.dpr
    readonly property real naturalHeight: picture.implicitHeight / root.dpr
    // In line with the message's text (its blocks' own side margin).
    readonly property real sideMargin: 10
    readonly property real room: Math.max(0, root.width - 2 * root.sideMargin)
    readonly property real fit: (root.naturalWidth > 0 && root.naturalHeight > 0 && root.room > 0)
        ? Math.min(1, root.room / root.naturalWidth, root.maxHeight / root.naturalHeight) : 0
    readonly property real shownWidth: root.naturalWidth * root.fit
    readonly property real shownHeight: root.naturalHeight * root.fit

    component PictureButton: RippleButton {
        id: pictureButton
        property string symbol: ""
        property string tip: ""
        implicitWidth: 30
        implicitHeight: 30
        buttonRadius: Appearance.rounding.full
        colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1, 0.15)
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: pictureButton.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer1
        }
        StyledToolTip {
            text: pictureButton.tip
        }
    }

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 8
    implicitWidth: 200

    function open() {
        AppLaunch.spawn(["xdg-open", root.localPath]);
    }
    function copy() {
        Quickshell.execDetached(["sh", "-c", 'wl-copy --type "$(file -b --mime-type -- "$1")" < "$1"', "_", root.localPath]);
        root.say(Translation.tr("Copied"));
    }
    function save() {
        Quickshell.execDetached(["sh", "-c",
            'd="$HOME/Pictures/DAI"; mkdir -p "$d"; n=$(basename -- "$1"); t="$d/$n"; i=1; '
            + 'while [ -e "$t" ]; do t="$d/${n%.*}-$i.${n##*.}"; i=$((i+1)); done; cp -- "$1" "$t"',
            "_", root.localPath]);
        root.say(Translation.tr("Saved in Pictures/DAI"));
    }
    // What a button did, said for a moment in place of the caption.
    property string said: ""
    function say(message) {
        root.said = message;
        statusTimer.restart();
    }

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            topMargin: 4
            leftMargin: root.sideMargin
            rightMargin: root.sideMargin
        }
        spacing: 4

        Item {
            id: frame
            visible: !root.failed
            // Never wider than the message: a layout lets a preferred width
            // run past its edge.
            Layout.preferredWidth: Math.max(1, Math.min(root.room, root.shownWidth))
            Layout.maximumWidth: root.room
            Layout.preferredHeight: root.shownHeight > 0 ? root.shownHeight : 120

            Image {
                id: picture
                anchors.fill: parent
                source: root.localPath ? "file://" + encodeURI(root.localPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
                // Decoded at most 1600 px wide and high (a big screenshot, a
                // very tall picture: it is shown 480 high at most), never
                // upscaled: a smaller picture keeps its size.
                sourceSize.width: 1600
                sourceSize.height: 1600
                smooth: true
                mipmap: true
            }
            // Rounded edge and outline over the picture (a clipping item
            // draws nothing with Qt's software renderer).
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                radius: Appearance.rounding.small
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant
            }
            MaterialLoadingIndicator {
                anchors.centerIn: parent
                visible: picture.status === Image.Loading
                loading: visible
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.open()
            }

            Row {
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 6
                }
                spacing: 4
                opacity: area.containsMouse || openButton.hovered || copyButton.hovered || saveButton.hovered ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                PictureButton {
                    id: openButton
                    symbol: "open_in_new"
                    tip: Translation.tr("Open")
                    onClicked: root.open()
                }
                PictureButton {
                    id: copyButton
                    symbol: "content_copy"
                    tip: Translation.tr("Copy")
                    onClicked: root.copy()
                }
                PictureButton {
                    id: saveButton
                    symbol: "download"
                    tip: Translation.tr("Save in Pictures")
                    onClicked: root.save()
                }
            }
        }

        StyledText {
            visible: root.failed
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            text: Translation.tr("Picture not found: %1").arg(root.path)
        }
        StyledText {
            id: status
            visible: text !== "" && !root.failed
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            text: root.said !== "" ? root.said : root.alt
            Timer {
                id: statusTimer
                interval: 1800
                onTriggered: root.said = ""
            }
        }
    }
}
