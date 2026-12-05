import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// The corner handle of a card whose width is a number of grid columns
// (DesktopWidgets.spanWidth) and whose height follows its content
// (DesktopWidgets.cardHeight): dragging steps a whole column at a time, shown
// live, then kept for this monitor as `columns`. The widget declares
//   readonly property int columns: DesktopWidgets… (its saved value)
//   property int columnsDragged: 0
// and sizes itself from `columnsDragged || columns`.
ResizeHandler {
    id: resizer
    required property Item widget
    property int minColumns: 2
    property int maxColumns: 4

    anchorItem: resizer.widget
    hoverActive: resizer.widget.containsMouse
    locked: Config.options.background.widgetsLocked
    currentWidth: resizer.widget.width
    onResized: newWidth => {
        resizer.widget.columnsDragged = DesktopWidgets.columnsFor(newWidth, resizer.minColumns, resizer.maxColumns);
    }
    onResizeFinished: {
        if (resizer.widget.columnsDragged > 0)
            resizer.widget.setScreenValues({ columns: resizer.widget.columnsDragged });
        resizer.widget.columnsDragged = 0;
    }
}
