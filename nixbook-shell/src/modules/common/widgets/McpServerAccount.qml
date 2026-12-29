import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The API key of one of DAI's self-hosted servers (Settings > Apps &
// accounts > Dawarich, AirTrail, Paperless), through its helper's `credentials`: the key
// goes on stdin to the keyring once the server took it, never into
// config.json. The switch and the address are settings, on the page.
ColumnLayout {
    id: root
    // Its name in the assistant's servers (Ai.assistantMcpServers), and the
    // user's word for it.
    required property string server
    required property string title
    // The address as typed, saved or not.
    required property string url
    // Where its key is made and what DAI does with it.
    property string hint: ""
    // The address the key was accepted on, to keep in the settings.
    signal accepted(string url)

    readonly property string bin: Ai.assistantMcpServers[root.server]?.command ?? ""
    // {has_key, key_source: env|file|keyring|null}
    property var conn: ({})
    property string status: ""
    property bool busy: false
    readonly property bool fixedKey: ["env", "file"].includes(root.conn.key_source ?? "")
    readonly property bool canSave: !root.busy && root.url !== "" && (key.text !== "" || root.conn.has_key === true)
    spacing: 6

    function run(args, input, then) {
        if (root.bin === "") return;
        runner.createObject(root, { input: input, then: then, command: [root.bin, "credentials", ...args],
            environment: Ai.switchedMcpServers[root.server]?.env ?? {} });
    }
    function refresh() {
        root.run(["status"], "", (ok, answer) => root.conn = ok ? answer : {});
    }
    function check(what) {
        const typed = key.text;
        root.busy = true;
        root.status = "";
        root.run([what, root.url], typed, (ok, answer) => {
            root.busy = false;
            if (!ok) {
                root.status = answer.error ?? "";
                return;
            }
            if (what === "save") {
                key.text = "";
                root.accepted(answer.url);
            }
            root.refresh();
            root.status = answer.readOnly
                ? Translation.tr("%1: connected, %2 tools, read-only key (DAI can read but not change)").arg(answer.server).arg(answer.tools)
                : Translation.tr("%1: connected, %2 tools").arg(answer.server).arg(answer.tools);
        });
    }
    // The helpers' paths are read asynchronously.
    onBinChanged: root.refresh()
    Component.onCompleted: root.refresh()

    Component {
        id: runner
        Process {
            id: proc
            property string input
            property var then
            stdinEnabled: true
            stdout: StdioCollector { id: out }
            Component.onCompleted: proc.running = true
            onRunningChanged: {
                if (!proc.running) return;
                proc.write(proc.input + "\n");
                proc.input = "";
                proc.stdinEnabled = false;
            }
            onExited: code => {
                let answer = null;
                try {
                    answer = JSON.parse(out.text);
                } catch (e) {}
                const done = proc.then;
                proc.destroy();
                done(code === 0 && answer?.ok === true, answer ?? { error: Translation.tr("Couldn't run the %1 helper").arg(root.title) });
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.fixedKey
        wrapMode: Text.WordWrap
        color: Appearance.colors.colSubtext
        text: Translation.tr("API key: set outside the shell (%1).").arg(`${root.server.toUpperCase()}_API_KEY, _API_KEY_FILE`)
    }
    MaterialTextField {
        id: key
        Layout.fillWidth: true
        visible: !root.fixedKey
        placeholderText: root.conn.has_key
            ? Translation.tr("API key (saved: leave empty to keep it)")
            : Translation.tr("API key")
        echoMode: TextInput.Password
        onAccepted: if (root.canSave) root.check("save")
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        RippleButtonWithIcon {
            buttonRadius: Appearance.rounding.small
            enabled: root.canSave
            materialIcon: "link"
            mainText: root.busy ? Translation.tr("Checking…") : Translation.tr("Save and check")
            onClicked: root.check("save")
        }
        RippleButtonWithIcon {
            buttonRadius: Appearance.rounding.small
            visible: root.conn.has_key === true
            enabled: root.canSave
            materialIcon: "network_check"
            mainText: Translation.tr("Test")
            onClicked: root.check("test")
        }
        RippleButtonWithIcon {
            buttonRadius: Appearance.rounding.small
            visible: root.url !== ""
            materialIcon: "open_in_new"
            mainText: Translation.tr("Open %1").arg(root.title)
            onClicked: AppLaunch.openUrl(root.url)
        }
        RippleButtonWithIcon {
            buttonRadius: Appearance.rounding.small
            visible: root.conn.key_source === "keyring"
            enabled: !root.busy
            materialIcon: "key_off"
            mainText: Translation.tr("Forget the key")
            onClicked: root.run(["forget"], "", (ok, answer) => {
                root.refresh();
                root.status = ok ? Translation.tr("Forgotten.") : (answer.error ?? "");
            })
        }
    }
    StyledText {
        Layout.fillWidth: true
        visible: root.status.length > 0
        wrapMode: Text.WordWrap
        text: root.status
    }
    StyledText {
        Layout.fillWidth: true
        visible: root.hint.length > 0
        wrapMode: Text.WordWrap
        color: Appearance.colors.colSubtext
        text: root.hint
    }
}
