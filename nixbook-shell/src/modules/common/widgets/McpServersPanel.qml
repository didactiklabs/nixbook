import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The MCP servers the user adds for DAI (Settings > Assistant > MCP servers,
// services/McpServers.qml): a field for whatever a server's page gives, the
// well-known ones as buttons, then a card per server: its state, its sign-in
// or key, its switch.
ColumnLayout {
    id: root
    spacing: 10
    property string said: ""
    readonly property bool adding: McpServers.busy[""] !== undefined

    component PanelButton: RippleButtonWithIcon {
        buttonRadius: Appearance.rounding.small
        opacity: enabled ? 1 : 0.5
    }
    component Note: StyledText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: Appearance.colors.colSubtext
        visible: text.length > 0
    }

    function add(text, name) {
        if (root.adding || text.trim() === "") return;
        root.said = "";
        McpServers.add(text, name, answer => {
            root.said = answer.ok ? "" : (answer.error ?? "");
            if (answer.ok) field.text = "";
        });
    }

    Note {
        text: Translation.tr("Give DAI the tools of other apps and services through their MCP servers. Paste what the server's page gives: its address, its command, or its configuration (JSON). If it has a sign-in, your browser opens for it. Keys and sign-ins stay in your keyring. A server that runs as a command is a program on your computer: add only ones you trust.")
    }
    MaterialTextArea {
        id: field
        Layout.fillWidth: true
        placeholderText: Translation.tr("https://…, npx …, or { \"mcpServers\": … }")
        // Enter adds; Shift+Enter is a new line.
        Keys.onPressed: event => {
            if (![Qt.Key_Return, Qt.Key_Enter].includes(event.key) || (event.modifiers & Qt.ShiftModifier)) return;
            event.accepted = true;
            root.add(field.text);
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        PanelButton {
            enabled: !root.adding && field.text.trim() !== ""
            materialIcon: "add"
            mainText: root.adding ? Translation.tr("Checking…") : Translation.tr("Add")
            onClicked: root.add(field.text)
        }
        Repeater {
            model: McpServers.popular.filter(p => !McpServers.names.includes(p.name) && !Ai.nixMcpServers[p.name])
            delegate: PanelButton {
                required property var modelData
                enabled: !root.adding
                materialIcon: "extension"
                mainText: modelData.title
                onClicked: root.add(modelData.url, modelData.name)
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        visible: root.said.length > 0
        wrapMode: Text.WordWrap
        color: Appearance.m3colors.m3error
        text: root.said
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: McpServers.names.length > 0
        spacing: 2
        Repeater {
            id: rows
            // By name: a card keeps what is being typed when its state changes.
            model: ScriptModel { values: McpServers.names }
            delegate: Rectangle {
                id: card
                required property string modelData
                required property int index
                readonly property string name: card.modelData
                readonly property var info: McpServers.servers[card.name] ?? ({})
                readonly property string doing: McpServers.busy[card.name] ?? ""
                readonly property bool remote: card.info.kind === "http"
                readonly property bool isReady: card.info.state === "ready"
                readonly property var preset: McpServers.popular.find(p => p.name === card.name)
                // The key's field, and the user's own client's: asked for, or
                // the only way in.
                property bool wantsKey: false
                property bool wantsClient: false
                readonly property bool keyShown: card.remote && !card.isReady && card.doing !== "login"
                    && (["key", "client"].includes(card.info.state) || card.wantsKey) || (card.isReady && card.wantsKey)
                property bool confirmRemove: false
                readonly property real outer: Appearance.rounding.normal
                readonly property real inner: Appearance.rounding.unsharpenmore

                Layout.fillWidth: true
                implicitHeight: content.implicitHeight + 20
                color: Appearance.colors.colLayer1
                topLeftRadius: card.index === 0 ? card.outer : card.inner
                topRightRadius: card.index === 0 ? card.outer : card.inner
                bottomLeftRadius: card.index === rows.count - 1 ? card.outer : card.inner
                bottomRightRadius: card.index === rows.count - 1 ? card.outer : card.inner

                function saveKey() {
                    if (key.text.trim() === "") return;
                    McpServers.secret(card.name, { key: key.text.trim() }, answer => {
                        if (answer.state === "ready") card.wantsKey = false;
                    });
                    key.text = "";
                }
                function saveBlanks() {
                    const values = {};
                    for (let i = 0; i < blanks.count; i++) {
                        const item = blanks.itemAt(i);
                        if (item && item.text.trim() !== "") values[item.modelData] = item.text.trim();
                    }
                    McpServers.secret(card.name, card.remote ? { headers: values } : { env: values });
                }

                ColumnLayout {
                    id: content
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                    spacing: 6

                    ConfigSwitch {
                        configKey: "ai.claudeCode.mcpServersOff"
                        enabled: !nixManaged
                        buttonIcon: card.remote ? "cloud" : "terminal"
                        text: McpServers.title(card.name)
                        checked: !(Config.options.ai.claudeCode.mcpServersOff ?? []).includes(card.name)
                        onCheckedChanged: {
                            const off = Config.options.ai.claudeCode.mcpServersOff ?? [];
                            if (checked === !off.includes(card.name)) return;
                            Config.options.ai.claudeCode.mcpServersOff = checked
                                ? off.filter(n => n !== card.name) : [...off, card.name];
                        }
                    }
                    Note {
                        Layout.leftMargin: 8
                        wrapMode: Text.WrapAnywhere
                        text: card.info.where ?? ""
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        wrapMode: Text.WordWrap
                        readonly property string failure: McpServers.errors[card.name] || card.info.error || ""
                        color: failure.length > 0 && card.doing === "" ? Appearance.m3colors.m3error : Appearance.colors.colOnLayer1
                        text: card.doing === "login" ? Translation.tr("Sign in on the page that opened in your browser.")
                            : card.doing !== "" ? Translation.tr("Checking…")
                            : failure.length > 0 ? failure
                            : card.isReady ? (card.info.auth === "oauth" ? Translation.tr("Signed in, %1 tools") : Translation.tr("Ready, %1 tools")).arg(card.info.tools ?? 0)
                            : card.info.state === "login" ? Translation.tr("Sign in to use it.")
                            : card.info.state === "key" ? Translation.tr("It needs an API key.")
                            : card.info.state === "client" ? Translation.tr("It needs an API key: a token made on its site.")
                            : card.info.state === "fill" ? Translation.tr("Fill in what its configuration left blank.")
                            : Translation.tr("Not checked yet.")
                    }

                    // What a pasted configuration left to fill in.
                    Repeater {
                        id: blanks
                        model: card.info.state === "fill" ? (card.info.needs ?? []) : []
                        delegate: MaterialTextField {
                            required property string modelData
                            Layout.fillWidth: true
                            enabled: card.doing === ""
                            placeholderText: modelData
                            echoMode: TextInput.Password
                            onAccepted: card.saveBlanks()
                        }
                    }
                    MaterialTextField {
                        id: key
                        Layout.fillWidth: true
                        visible: card.keyShown
                        enabled: card.doing === ""
                        placeholderText: Translation.tr("API key")
                        echoMode: TextInput.Password
                        onAccepted: card.saveKey()
                    }
                    MaterialTextField {
                        id: clientId
                        Layout.fillWidth: true
                        visible: card.wantsClient
                        placeholderText: Translation.tr("Client ID")
                    }
                    MaterialTextField {
                        id: clientSecret
                        Layout.fillWidth: true
                        visible: card.wantsClient
                        placeholderText: Translation.tr("Client secret")
                        echoMode: TextInput.Password
                    }
                    Note {
                        visible: card.wantsClient
                        text: Translation.tr("Register an OAuth app on the service's site with the redirect address %1.").arg("http://localhost:33419/callback")
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        PanelButton {
                            visible: card.doing === "login"
                            materialIcon: "close"
                            mainText: Translation.tr("Cancel")
                            onClicked: McpServers.cancel(card.name)
                        }
                        PanelButton {
                            visible: McpServers.loginPages[card.name] !== undefined
                            materialIcon: "open_in_new"
                            mainText: Translation.tr("Open the page again")
                            onClicked: AppLaunch.openUrl(McpServers.loginPages[card.name])
                        }
                        PanelButton {
                            visible: McpServers.loginPages[card.name] !== undefined
                            materialIcon: "content_copy"
                            mainText: Translation.tr("Copy link")
                            onClicked: Clipboard.copy(McpServers.loginPages[card.name])
                        }
                        PanelButton {
                            visible: card.info.state === "fill"
                            enabled: card.doing === ""
                            materialIcon: "check"
                            mainText: Translation.tr("Save and check")
                            onClicked: card.saveBlanks()
                        }
                        PanelButton {
                            visible: card.keyShown
                            enabled: card.doing === "" && key.text.trim() !== ""
                            materialIcon: "key"
                            mainText: Translation.tr("Save and check")
                            onClicked: card.saveKey()
                        }
                        PanelButton {
                            visible: card.keyShown && (card.preset?.keyPage ?? "") !== ""
                            materialIcon: "open_in_new"
                            mainText: Translation.tr("Make a token")
                            onClicked: AppLaunch.openUrl(card.preset.keyPage)
                        }
                        // One that works without an account may still have a sign-in.
                        PanelButton {
                            visible: card.remote && card.doing !== "login" && (card.info.state === "login" || card.wantsClient
                                || (card.isReady && !card.info.auth))
                            enabled: card.doing === "" && (!card.wantsClient || clientId.text.trim() !== "")
                            materialIcon: "login"
                            mainText: Translation.tr("Sign in")
                            onClicked: {
                                const client = card.wantsClient
                                    ? { clientId: clientId.text.trim(), clientSecret: clientSecret.text.trim() } : {};
                                clientSecret.text = "";
                                McpServers.login(card.name, client, answer => {
                                    if (answer.ok) card.wantsClient = false;
                                });
                            }
                        }
                        PanelButton {
                            visible: card.info.state === "client" && !card.wantsClient
                            enabled: card.doing === ""
                            materialIcon: "app_registration"
                            mainText: Translation.tr("Use my own OAuth app")
                            onClicked: card.wantsClient = true
                        }
                        PanelButton {
                            visible: card.remote && !card.keyShown && card.doing !== "login" && card.info.auth !== "oauth"
                            enabled: card.doing === ""
                            materialIcon: "key"
                            mainText: card.info.auth === "key" ? Translation.tr("Change the key") : Translation.tr("Use an API key")
                            onClicked: card.wantsKey = true
                        }
                        PanelButton {
                            visible: card.doing !== "login" && card.info.state !== "fill"
                            enabled: card.doing === ""
                            materialIcon: "network_check"
                            mainText: Translation.tr("Test")
                            onClicked: McpServers.test(card.name)
                        }
                        PanelButton {
                            visible: card.doing !== "login" && card.info.auth !== undefined
                            enabled: card.doing === ""
                            materialIcon: "logout"
                            mainText: card.info.auth === "oauth" ? Translation.tr("Sign out") : Translation.tr("Forget the key")
                            onClicked: McpServers.logout(card.name)
                        }
                        PanelButton {
                            visible: card.doing !== "login"
                            enabled: card.doing === ""
                            materialIcon: "delete"
                            mainText: card.confirmRemove ? Translation.tr("Really remove?") : Translation.tr("Remove")
                            onClicked: {
                                if (card.confirmRemove) McpServers.remove(card.name);
                                else {
                                    card.confirmRemove = true;
                                    unconfirm.restart();
                                }
                            }
                            Timer {
                                id: unconfirm
                                interval: 3000
                                onTriggered: card.confirmRemove = false
                            }
                        }
                    }
                }
            }
        }
    }
}
