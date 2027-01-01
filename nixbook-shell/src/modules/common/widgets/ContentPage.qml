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

    // The page's sections on show, in order (the settings window lists them
    // above a long page), and going to one.
    readonly property var sections: {
        const found = [];
        const walk = item => {
            for (const c of Array.from(item.children)) {
                if (!c.visible) continue;
                if (c.sectionId !== undefined) {
                    if (c.title) found.push(c);
                } else walk(c);
            }
        };
        walk(contentColumn);
        return found;
    }
    function topOf(section) {
        return contentColumn.y + section.mapToItem(contentColumn, 0, 0).y;
    }
    function reveal(section) {
        if (section.collapsed) section.toggleCollapsed();
        revealTimer.section = section;
        revealTimer.restart(); // once it has its height
    }
    Timer {
        id: revealTimer
        property Item section: null
        interval: section?.collapsed === false ? 30 : 230
        onTriggered: if (section) root.contentY = Math.max(0, Math.min(root.topOf(section) - 10, root.contentHeight - root.height))
    }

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

    // The setting Tab goes to is brought into view.
    readonly property Item focused: root.Window.activeFocusItem
    onFocusedChanged: {
        if (!root.focused?.visualFocus) return;
        let p = root.focused;
        while (p && p !== contentColumn) p = p.parent;
        if (!p) return;
        const y = contentColumn.y + root.focused.mapToItem(contentColumn, 0, 0).y;
        const room = 60;
        if (y < root.contentY + room) root.contentY = Math.max(0, y - room);
        else if (y + root.focused.height > root.contentY + root.height - room)
            root.contentY = Math.min(root.contentHeight - root.height, y + root.focused.height + room - root.height);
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
