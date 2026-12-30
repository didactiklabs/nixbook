import qs
import qs.modules.common.models.quickToggles
import qs.services
import QtQuick

AndroidQuickToggleButton {
    toggleModel: AirplaneModeToggle {}
    // Changed elsewhere meanwhile (the keyboard's key, a terminal).
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen) AirplaneMode.refresh();
        }
    }
}
