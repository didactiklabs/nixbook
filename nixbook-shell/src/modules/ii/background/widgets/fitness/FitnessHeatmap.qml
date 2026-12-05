import QtQuick
import qs
import qs.modules.common
import qs.modules.common.functions

// The last weeks as a heatmap, a column a week, Monday at the top, today at
// the bottom right. `days`: [{date: "YYYY-MM-DD", …}] oldest first;
// `colorFor(day)`: its cell's colour; `describe(day)`: what hovering it says
// (in `hovered`). One hover handler for the whole grid, the cell worked out
// from the pointer's position (a handler per cell made 84 for the pointer to
// go through on every move over the card).
Grid {
    id: root
    property var days: []
    property var colorFor: day => "transparent"
    property var describe: day => ""
    property int cell: 9
    property string hovered: ""

    rows: 7
    flow: Grid.TopToBottom
    spacing: 2

    // Blank cells before the first day, so each row is a weekday.
    readonly property int lead: {
        if (root.days.length === 0) return 0;
        const d = new Date(root.days[0].date + "T12:00:00");
        return (d.getDay() + 6) % 7;
    }
    readonly property color emptyColor: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.88)

    // The day under (x, y), or null; the gap after a cell counts as the
    // cell (no flicker between cells).
    function dayAt(x, y) {
        const step = root.cell + root.spacing;
        const col = Math.floor(x / step), row = Math.floor(y / step);
        if (row < 0 || row > 6 || col < 0) return null;
        const i = col * 7 + row - root.lead;
        return i >= 0 && i < root.days.length ? root.days[i] : null;
    }
    HoverHandler {
        id: hover
        onPointChanged: {
            const day = hover.hovered ? root.dayAt(hover.point.position.x, hover.point.position.y) : null;
            root.hovered = day ? root.describe(day) : "";
        }
        onHoveredChanged: if (!hover.hovered) root.hovered = ""
    }

    Repeater {
        model: root.lead
        delegate: Item {
            width: root.cell
            height: root.cell
        }
    }
    Repeater {
        model: root.days
        delegate: Rectangle {
            id: cellItem
            required property var modelData
            required property int index
            width: root.cell
            height: root.cell
            radius: 2
            color: root.colorFor(cellItem.modelData) ?? root.emptyColor
            border.width: cellItem.index === root.days.length - 1 ? 1 : 0
            border.color: Appearance.colors.colOnLayer1
        }
    }
}
