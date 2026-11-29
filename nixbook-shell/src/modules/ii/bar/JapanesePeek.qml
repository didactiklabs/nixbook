import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Learning Japanese: the interface in your language and back, in one click
// (JapanesePeekButton; Mod+Shift+J); right click: practise with DAI.
// Invisible, so its group collapses, while no Japanese level is on. Its
// hover card opens below the bar, as the bar's other icons' do.
JapanesePeekButton {
    id: root
    compact: true
    implicitWidth: 32
    implicitHeight: 32

    HoverHandler { id: hover }
    readonly property bool containsMouse: hover.hovered

    StyledPopup {
        hoverTarget: root
        ColumnLayout {
            spacing: 2
            StyledText {
                text: Translation.peekActive ? "日本語に戻る" : Translation.tr("Show in my language")
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnSurface
            }
            StyledText {
                text: "Mod+Shift+J · " + Translation.tr("Right click: practise Japanese with DAI")
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.italic: true
                color: Appearance.colors.colSubtext
            }
        }
    }
}
