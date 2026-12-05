import QtQuick
import qs
import qs.modules.common
import qs.modules.common.functions

// The last weeks as a heatmap, a column a week, Monday at the top, today at
// the bottom right. `days`: [{date: "YYYY-MM-DD", …}] oldest first;
// `colorFor(day)`: its cell's colour; `describe(day)`: what hovering it says
// (in `hovered`).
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
            readonly property bool today: cellItem.index === root.days.length - 1
            width: root.cell
            height: root.cell
            radius: 2
            color: root.colorFor(cellItem.modelData) ?? root.emptyColor
            border.width: cellItem.today ? 1 : 0
            border.color: Appearance.colors.colOnLayer1
            HoverHandler {
                onHoveredChanged: {
                    if (hovered) root.hovered = root.describe(cellItem.modelData);
                    else if (root.hovered === root.describe(cellItem.modelData)) root.hovered = "";
                }
            }
        }
    }
}
