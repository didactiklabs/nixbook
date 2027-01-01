pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Screensharing and mic activity.
 */
Singleton {
    id: root

    property bool screenSharing: Pipewire.linkGroups.values.filter(pwlg => pwlg.source.type === PwNodeType.VideoSource).map(pwlg => pwlg.target)
    // Something records a microphone, the echo-cancelled one too; not what
    // stands between it and the apps (the canceller, EasyEffects).
    readonly property bool micActive: Pipewire.linkGroups.values.some(g => g.source?.type === PwNodeType.AudioSource
        && g.target?.type === PwNodeType.AudioInStream && !/^(nixbook-echo-cancel|ee_|easyeffects)/.test(g.target?.name ?? ""))
}
