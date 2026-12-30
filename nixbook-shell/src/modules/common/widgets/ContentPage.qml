import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

StyledFlickable {
    id: root
    property real baseWidth: 680
    property bool forceWidth: false
    property real bottomContentPadding: Config.options.settings.style === "minimal" ? 40 : 90

    default property alias data: contentColumn.data

    // Scrolls to the section (or subsection) whose title has these words
    // (GlobalStates.settingsPage "Page:section").
    function goTo(term) {
        const t = String(term).toLowerCase().trim();
        const find = item => {
            const children = Array.from(item.children);
            const here = children.find(c => c.title && String(c.title).toLowerCase().includes(t));
            if (here) return here;
            for (const c of children) {
                const found = find(c);
                if (found) return found;
            }
            return null;
        };
        const target = find(contentColumn);
        if (target) root.contentY = Math.max(0, Math.min(target.mapToItem(contentColumn, 0, 0).y, root.contentHeight - root.height));
    }

    clip: true
    contentHeight: contentColumn.implicitHeight + root.bottomContentPadding // Add some padding at the bottom
    implicitWidth: contentColumn.implicitWidth
    
    ColumnLayout {
        id: contentColumn
        // Shrinks with a narrow window instead of overflowing it.
        width: root.forceWidth ? Math.min(root.baseWidth, root.width - 32) : Math.max(root.baseWidth, implicitWidth)
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            margins: 20
        }
        spacing: 30
    }

}
