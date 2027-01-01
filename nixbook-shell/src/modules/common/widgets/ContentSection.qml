import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.widgets

ColumnLayout {
    id: root
    property var shape: MaterialShape.Shape.Clover4Leaf
    property string title
    property string icon: ""
    property var bgColor: Appearance.colors.colSecondaryContainer
    property bool collapsible: true
    default property alias data: sectionContent.data

    readonly property string sectionId: root.title
    readonly property bool collapsed: root.collapsible && Config.options.settings.collapsedSections.includes(root.sectionId)

    function toggleCollapsed() {
        if (!root.collapsible) return
        let list = Config.options.settings.collapsedSections.slice()
        const idx = list.indexOf(root.sectionId)
        if (idx === -1) list.push(root.sectionId)
        else list.splice(idx, 1)
        Config.options.settings.collapsedSections = list
        Config.save()
    }

    // Every section beside this one folded, or all unfolded when it is.
    function toggleAll() {
        const ids = Array.from(root.parent?.children ?? []).filter(s => s.sectionId !== undefined && s.collapsible).map(s => s.sectionId)
        const others = Config.options.settings.collapsedSections.filter(id => !ids.includes(id))
        Config.options.settings.collapsedSections = root.collapsed ? others : others.concat(ids)
        Config.save()
    }

    Layout.fillWidth: true
    spacing: 6

    // Hidden when the settings menu's "Editable only" filter hides every
    // setting inside (see NixManaged.allFiltered).
    // Set `shown` (not `visible`) to hide this conditionally from a page: an
    // instance's `visible:` would replace the filter binding below.
    property bool shown: true
    visible: root.shown && !NixManaged.allFiltered(root)

    Item {
        id: header
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight

        RowLayout {
            id: headerRow
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 6

            MaterialShapeWrappedMaterialSymbol {
                text: root.icon
                iconSize: Appearance.font.pixelSize.large + 1
                wrappedShape: root.shape
                color: bgColor
            }
            StyledText {
                text: root.title
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.Medium
                color: Appearance.colors.colOnSecondaryContainer
            }

            Item { Layout.fillWidth: true }

            MaterialSymbol {
                visible: root.collapsible
                text: root.collapsed ? "expand_more" : "expand_less"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnSecondaryContainer
                opacity: root.collapsed || headerMouse.containsMouse ? 0.8 : 0.3
            }
        }

        // A click folds it, a right click all those of the page.
        MouseArea {
            id: headerMouse
            hoverEnabled: true
            anchors.fill: parent
            enabled: root.collapsible
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: root.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => mouse.button === Qt.RightButton ? root.toggleAll() : root.toggleCollapsed()
        }
    }

    Item {
        Layout.fillWidth: true
        clip: true
        implicitHeight: root.collapsed ? 0 : sectionContent.implicitHeight
        // Not `implicitHeight > 0` alone: once every child was hidden (e.g. by
        // the "Editable only" filter) this box hid itself, its children then
        // counted as invisible to the layout, the height stayed 0 and the
        // section never came back.
        visible: !root.collapsed || implicitHeight > 0

        Behavior on implicitHeight {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            id: sectionContent
            width: parent.width
            spacing: 4
        }
    }
}