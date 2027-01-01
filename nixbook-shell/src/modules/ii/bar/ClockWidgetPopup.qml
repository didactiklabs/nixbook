import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// The bar's clock, hovered: the date in full and what comes next. The rest of
// the day is a click away (the right panel's Overview).
StyledPopup {
    id: root
    property var today: new Date()

    ColumnLayout {
        id: content
        spacing: 6
        // Again at each opening: it stays built, and events end.
        readonly property var next: {
            root.active;
            return CalendarEvents.upcoming(1)[0] ?? null;
        }

        StyledText {
            text: Translation.locale.toString(root.today, Translation.japaneseDates ? "yyyy年M月d日 dddd" : "dddd d MMMM yyyy")
            font.pixelSize: Appearance.font.pixelSize.large
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer1
        }

        RowLayout {
            visible: content.next !== null
            spacing: 8
            Rectangle {
                implicitWidth: 4
                implicitHeight: 16
                radius: 2
                color: content.next?.color || Appearance.colors.colPrimary
            }
            StyledText {
                Layout.maximumWidth: 240 * Math.max(1, Appearance.textScale)
                elide: Text.ElideRight
                textFormat: Text.PlainText // an invitation's: anyone's words
                text: content.next?.summary ?? ""
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                text: {
                    root.active;
                    return content.next ? CalendarEvents.whenText(content.next) : "";
                }
                color: Appearance.colors.colSubtext
            }
        }
        StyledText {
            visible: content.next === null
            text: Translation.tr("Nothing in the next days")
            color: Appearance.colors.colSubtext
        }
    }
}
