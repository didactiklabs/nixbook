import qs
import qs.services
import qs.modules.common

// The system's updates: checks now and opens their panel, in the bar, whose
// widget is hidden while there is none.
QuickToggleModel {
    name: Translation.tr("Updates")
    statusText: UpdateState.updating ? Translation.tr("Updating...") : UpdateState.checking ? Translation.tr("Checking...")
        : UpdateState.lastResult === "failed" ? Translation.tr("Failed") : UpdateState.stagedLatest ? Translation.tr("Restart to apply")
        : UpdateState.updateAvailable ? Translation.tr("Available") : Translation.tr("Up to date")
    toggled: UpdateState.needsAction || UpdateState.updating
    icon: "deployed_code_update"
    available: UpdateState.repoUrl !== ""
    mainAction: () => {
        if (!GlobalStates.sidebarRightPinned) GlobalStates.sidebarRightOpen = false;
        UpdateState.checkUpdate();
        GlobalStates.barPanelAsked("updates");
    }
    tooltipText: Translation.tr("Check for a system update, and install it")
}
