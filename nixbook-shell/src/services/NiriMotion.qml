pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Reduce motion (Settings > Appearance > Text and motion) outside the shell:
 * niri's animations off and GNOME's enable-animations, which GTK apps and
 * web pages (prefers-reduced-motion) follow.
 *
 * niri reads it from nixbook-shell-animations.kdl beside its config, which
 * has to include that file (optional=true, last; nixbook's does): empty but
 * while motion is reduced. Without a niri config here, nothing is written.
 */
Singleton {
    id: root

    readonly property string dir: `${FileUtils.trimFileProtocol(Directories.config)}/niri`
    readonly property bool still: Appearance.still

    function load() {}

    function write() {
        if (!Config.ready || !niriConfig.text())
            return;
        const kdl = root.still ? "animations {\n    off\n}\n" : "";
        // Unchanged: don't make niri reload its config for nothing.
        if (kdl !== motionFile.text())
            motionFile.setText(kdl);
    }

    onStillChanged: {
        root.write();
        if (Config.ready) Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "enable-animations", root.still ? "false" : "true"]);
    }
    Connections {
        target: Config
        function onReadyChanged() { root.write() }
    }
    Component.onCompleted: root.write()

    FileView {
        id: niriConfig
        path: `${root.dir}/config.kdl`
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: motionFile
        path: `${root.dir}/nixbook-shell-animations.kdl`
        blockLoading: true
        // Missing until Reduce motion is first used.
        printErrors: false
    }
}
