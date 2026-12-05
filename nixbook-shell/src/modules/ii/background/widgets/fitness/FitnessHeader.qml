import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// A SparkyFitness widget's title row: its icon and name, then refresh and
// open SparkyFitness in the browser.
RowLayout {
    id: root
    property string symbol: ""
    property string title: ""
    spacing: 6

    MaterialSymbol {
        text: root.symbol
        iconSize: Appearance.font.pixelSize.larger
        color: Appearance.colors.colPrimary
    }
    StyledText {
        Layout.fillWidth: true
        text: root.title
        elide: Text.ElideRight
        font.pixelSize: Appearance.font.pixelSize.large
        font.weight: Font.Medium
        color: Appearance.colors.colOnPrimaryContainer
    }
    HeaderButton {
        visible: SparkyFitness.ready
        symbol: "refresh"
        spinning: SparkyFitness.loading
        tip: Translation.tr("Refresh")
        onActivated: SparkyFitness.refresh(true)
    }
    HeaderButton {
        visible: SparkyFitness.url.length > 0
        symbol: "open_in_new"
        tip: Translation.tr("Open SparkyFitness")
        onActivated: SparkyFitness.open("")
    }

    component HeaderButton: RippleButton {
        id: hb
        property string symbol: ""
        property string tip: ""
        property bool spinning: false
        signal activated()
        implicitWidth: 26
        implicitHeight: 26
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        releaseAction: () => hb.activated()
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: hb.symbol
            iconSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colPrimary
            // Dimmed while it loads (no endless animation on the desktop).
            opacity: hb.spinning ? 0.35 : 1
        }
        StyledToolTip {
            text: hb.tip
        }
    }
}
