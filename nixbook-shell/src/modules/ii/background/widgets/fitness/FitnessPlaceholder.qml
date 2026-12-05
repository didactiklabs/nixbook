import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// What a SparkyFitness widget shows until it has the day: why, and the way
// to set it up.
ColumnLayout {
    id: root
    spacing: 10

    readonly property bool needsSetup: !SparkyFitness.enabled || (!SparkyFitness.ready && !SparkyFitness.loading)

    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: 12
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: Appearance.colors.colOnPrimaryContainer
        opacity: 0.85
        text: !SparkyFitness.available ? Translation.tr("SparkyFitness isn't installed on this computer")
            : !SparkyFitness.enabled ? Translation.tr("Turn on SparkyFitness in Settings > Apps & accounts")
            : !SparkyFitness.ready ? Translation.tr("Add your SparkyFitness address and API key in Settings > Apps & accounts")
            : SparkyFitness.error.length > 0 ? SparkyFitness.error
            : Translation.tr("Loading…")
    }
    FitnessButton {
        Layout.fillWidth: true
        visible: SparkyFitness.available && (root.needsSetup || SparkyFitness.error.length > 0)
        symbol: root.needsSetup ? "settings" : "refresh"
        label: root.needsSetup ? Translation.tr("Open settings") : Translation.tr("Refresh")
        onActivated: root.needsSetup ? SparkyFitness.openSettings() : SparkyFitness.refresh(true)
    }
}
