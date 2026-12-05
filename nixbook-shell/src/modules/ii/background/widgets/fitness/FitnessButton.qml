import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.widgets

// A SparkyFitness widget's pill button.
RippleButton {
    id: root
    property string symbol: ""
    property string label: ""
    property bool primary: false
    signal activated()
    implicitHeight: 34
    buttonRadius: Appearance.rounding.full
    colBackground: root.primary ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
    colBackgroundHover: root.primary ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
    colRipple: root.primary ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2Active
    releaseAction: () => root.activated()
    contentItem: RowLayout {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, root.width - 24)
        spacing: 6
        MaterialSymbol {
            text: root.symbol
            iconSize: Appearance.font.pixelSize.normal
            color: root.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
        StyledText {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            font.weight: Font.DemiBold
            color: root.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
    }
}
