import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.sidebarLeft.aiChat
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io

Item {
    id: root
    property real padding: 4
    property var inputField: messageInputField
    property string commandPrefix: "/"

    property var suggestionQuery: ""
    property var suggestionList: []
    // The conversation history over the chat (Ctrl+H).
    property bool historyOpen: false
    function toggleHistory() {
        root.historyOpen = !root.historyOpen;
        if (!root.historyOpen) messageInputField.forceActiveFocus();
    }
    // The tabs' keys (ChatTabBar): Ctrl+T, Ctrl+W, Ctrl+Tab, Ctrl+Shift+Tab.
    function tabKey(event) {
        const mods = event.modifiers & ~Qt.KeypadModifier;
        if (mods === Qt.ControlModifier && event.key === Qt.Key_T) {
            Ai.newChat();
        } else if (mods === Qt.ControlModifier && event.key === Qt.Key_W) {
            Ai.closeChat(Ai.currentIndex);
        } else if (mods === Qt.ControlModifier && event.key === Qt.Key_Tab) {
            Ai.currentIndex = (Ai.currentIndex + 1) % Ai.chats.length;
        } else if ((mods === (Qt.ControlModifier | Qt.ShiftModifier)) && (event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab)) {
            Ai.currentIndex = (Ai.currentIndex + Ai.chats.length - 1) % Ai.chats.length;
        } else {
            return false;
        }
        root.historyOpen = false;
        messageInputField.forceActiveFocus();
        return true;
    }

    onFocusChanged: focus => {
        if (focus) {
            root.inputField.forceActiveFocus();
        }
    }

    Keys.onPressed: event => {
        if (root.tabKey(event)) {
            event.accepted = true;
            return;
        }
        if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_H) {
            root.toggleHistory();
            event.accepted = true;
            return;
        }
        if (root.historyOpen) return;
        messageInputField.forceActiveFocus();
        if (event.modifiers === Qt.NoModifier) {
            if (event.key === Qt.Key_PageUp) {
                messageListView.contentY = Math.max(0, messageListView.contentY - messageListView.height / 2);
                event.accepted = true;
            } else if (event.key === Qt.Key_PageDown) {
                messageListView.contentY = Math.min(Math.max(0, messageListView.contentHeight - messageListView.height), messageListView.contentY + messageListView.height / 2);
                event.accepted = true;
            }
        }
        if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_O) {
            Ai.clearMessages();
        }
    }

    property var allCommands: [
        {
            name: "help",
            description: Translation.tr("Quick questions answered from your configuration, and the chat commands"),
            execute: () => {
                const commands = root.allCommands.filter(c => c.name !== "test")
                    .map(c => `- \`${root.commandPrefix}${c.name}\` — ${c.description}`).join("\n");
                Ai.addMessage((ConfigAssistant.ready ? ConfigAssistant.helpText() + "\n\n" : "")
                    + `**${Translation.tr("Commands")}**\n${commands}`, Ai.interfaceRole);
            }
        },
        {
            name: "attach",
            description: Translation.tr("Attach a file for DAI to read"),
            execute: args => {
                Ai.attachFile(args.join(" ").trim());
            }
        },
        {
            name: "model",
            description: Translation.tr("Choose model"),
            execute: args => {
                Ai.setModel(args[0]);
            }
        },
        {
            name: "tool",
            description: Translation.tr("Set the tool to use for the model."),
            execute: args => {
                // console.log(args)
                if (args.length == 0 || args[0] == "get") {
                    Ai.addMessage(Translation.tr("Usage: %1tool TOOL_NAME").arg(root.commandPrefix), Ai.interfaceRole);
                } else {
                    const tool = args[0];
                    const switched = Ai.setTool(tool);
                    if (switched) {
                        Ai.addMessage(Translation.tr("Tool set to: %1").arg(tool), Ai.interfaceRole);
                    }
                }
            }
        },
        {
            name: "prompt",
            description: Translation.tr("Set the system prompt for the model."),
            execute: args => {
                if (args.length === 0 || args[0] === "get") {
                    Ai.printPrompt();
                    return;
                }
                Ai.loadPrompt(args.join(" ").trim());
            }
        },
        {
            name: "save",
            description: Translation.tr("Save chat"),
            execute: args => {
                const joinedArgs = args.join(" ");
                if (joinedArgs.trim().length == 0) {
                    Ai.addMessage(Translation.tr("Usage: %1save CHAT_NAME").arg(root.commandPrefix), Ai.interfaceRole);
                    return;
                }
                Ai.saveChat(joinedArgs);
            }
        },
        {
            name: "load",
            description: Translation.tr("Load chat"),
            execute: args => {
                const joinedArgs = args.join(" ");
                if (joinedArgs.trim().length == 0) {
                    Ai.addMessage(Translation.tr("Usage: %1load CHAT_NAME").arg(root.commandPrefix), Ai.interfaceRole);
                    return;
                }
                Ai.loadChat(joinedArgs);
            }
        },
        {
            name: "stop",
            description: Translation.tr("Stop the answer being written (and what DAI is doing)"),
            execute: () => {
                Ai.stopResponse();
            }
        },
        {
            name: "clear",
            description: Translation.tr("Start a new conversation (this one stays in the history)"),
            execute: () => {
                Ai.clearMessages();
            }
        },
        {
            // Learning Japanese: the practice conversation (as the Anki
            // widget's Practise and IPC japanese practice).
            name: "japanese",
            description: Translation.tr("Practise Japanese with DAI"),
            execute: () => {
                if (!Translation.japaneseOn)
                    Ai.addMessage(Translation.tr("Turn on Interface in Japanese first: Settings > General > Language."), Ai.interfaceRole);
                else if (!Ai.startJapanesePractice())
                    Ai.addMessage(Translation.tr("Japanese practice needs DAI (Claude Code) and online AI on."), Ai.interfaceRole);
            }
        },
        {
            name: "history",
            description: Translation.tr("The conversations to go back to (Ctrl+H)"),
            execute: () => {
                root.historyOpen = true;
            }
        },
    ]

    // Suggestions for a command's argument: `items` fuzzy-matched against
    // the word after "/command ", each match (its target) turned into a
    // suggestion by `entry`, given the prefix that completes the command
    // too while only the command is typed.
    function fuzzySuggestions(command, items, entry) {
        const text = messageInputField.text;
        root.suggestionQuery = text.split(" ")[1] ?? "";
        const prefix = text.trim().split(" ").length == 1 ? `${root.commandPrefix}${command} ` : "";
        const results = Fuzzy.go(root.suggestionQuery, items.map(item => ({
            name: Fuzzy.prepare(item),
            obj: item
        })), {
            all: true,
            key: "name"
        });
        return results.map(result => entry(result.target, prefix));
    }

    function handleInput(inputText) {
        // (A path isn't a command: "/home/me/x.log what is this?".)
        const word = inputText.split(/\s/)[0];
        if (word.startsWith(root.commandPrefix) && !word.slice(1).includes("/")) {
            // Handle special commands
            const command = inputText.split(" ")[0].substring(1);
            const args = inputText.split(" ").slice(1);
            const commandObj = root.allCommands.find(cmd => cmd.name === `${command}`);
            if (commandObj) {
                commandObj.execute(args);
            } else {
                Ai.addMessage(Translation.tr("Unknown command: ") + command, Ai.interfaceRole);
                if (messageInputField.text.length === 0) messageInputField.text = inputText;
            }
        } else {
            Ai.sendUserMessage(inputText);
        }

        // Always scroll to bottom when user sends a message
        messageListView.positionViewAtEnd();
    }

    ChatAttacher {
        id: attacher
        onAttached: path => Ai.attachFile(path)
    }

    component StatusItem: MouseArea {
        id: statusItem
        property string icon
        property string statusText
        property string description
        hoverEnabled: true
        implicitHeight: statusItemRowLayout.implicitHeight
        implicitWidth: statusItemRowLayout.implicitWidth

        RowLayout {
            id: statusItemRowLayout
            spacing: 0
            MaterialSymbol {
                text: statusItem.icon
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colSubtext
            }
            StyledText {
                font.pixelSize: Appearance.font.pixelSize.small
                text: statusItem.statusText
                color: Appearance.colors.colSubtext
                animateChange: true
            }
        }

        StyledToolTip {
            text: statusItem.description
            extraVisibleCondition: false
            alternativeVisibleCondition: statusItem.containsMouse
        }
    }

    component StatusButton: RippleButton {
        id: statusButton
        property string symbol
        property string hint
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer2Hover
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: statusButton.symbol
            iconSize: Appearance.font.pixelSize.huge
            color: statusButton.enabled ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer2Disabled
        }
        StyledToolTip {
            text: statusButton.hint
        }
    }

    component StatusSeparator: Rectangle {
        implicitWidth: 4
        implicitHeight: 4
        radius: implicitWidth / 2
        color: Appearance.colors.colOutlineVariant
    }

    ColumnLayout {
        id: columnLayout
        anchors {
            fill: parent
            margins: root.padding
        }
        spacing: root.padding

        ChatTabBar {
            Layout.fillWidth: true
        }
        ClaudeThreads {
            Layout.fillWidth: true
        }

        Item {
            // Messages
            Layout.fillWidth: true
            Layout.fillHeight: true
            id: messageListClip
            // Messages only reach the rounded corners once the list scrolls.
            // Applied a turn later (Qt.callLater): these depend on sizes, and switching
            // a layer on or off in the middle of a geometry change crashed Qt.
            readonly property bool layerWanted: !(messageListView.atYBeginning && messageListView.atYEnd)
            property bool layerOn: true
            function applyLayer() { messageListClip.layerOn = messageListClip.layerWanted; }
            onLayerWantedChanged: Qt.callLater(messageListClip.applyLayer)
            Component.onCompleted: Qt.callLater(messageListClip.applyLayer)
            layer.enabled: messageListClip.layerOn
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: swipeView.width
                    height: swipeView.height
                    radius: Appearance.rounding.small
                }
            }

            StyledRectangularShadow {
                z: 1
                target: statusBg
                opacity: messageListView.atYBeginning ? 0 : 1
                visible: opacity > 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
            Rectangle {
                id: statusBg
                z: 2
                visible: !root.historyOpen
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: 0
                }
                implicitWidth: statusRowLayout.implicitWidth + 10 * 2
                implicitHeight: Math.max(statusRowLayout.implicitHeight, 38)
                radius: Appearance.rounding.normal - root.padding
                color: messageListView.atYBeginning ? Appearance.colors.colLayer2 : Appearance.colors.colLayer2Base
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                RowLayout {
                    id: statusRowLayout
                    anchors.centerIn: parent
                    spacing: 10

                    StatusButton {
                        symbol: "history"
                        hint: Translation.tr("Conversations (Ctrl+H)")
                        onClicked: root.toggleHistory()
                    }
                    StatusSeparator {}
                    StatusItem {
                        icon: "token"
                        statusText: Ai.tokenCount.total > 0 ? Ai.tokenCount.total : "–"
                        description: Translation.tr("Total token count\nInput: %1\nOutput: %2").arg(Ai.tokenCount.input).arg(Ai.tokenCount.output)
                    }
                    StatusSeparator {}
                    StatusButton {
                        symbol: "add_comment"
                        hint: Translation.tr("New conversation (the current one stays in the history)")
                        enabled: Ai.messageIDs.length > 0
                        onClicked: {
                            Ai.clearMessages();
                            messageInputField.forceActiveFocus();
                        }
                    }
                }
            }

            ScrollEdgeFade {
                z: 1
                target: messageListView
                vertical: true
            }

            StyledListView { // Message list
                id: messageListView
                z: 0
                visible: !root.historyOpen
                anchors.fill: parent
                spacing: 10
                popin: false
                topMargin: statusBg.implicitHeight + statusBg.anchors.topMargin * 2
                // Messages are heavy (markdown, code highlighting): keep a few
                // screens of them built instead of re-parsing while scrolling.
                cacheBuffer: Math.max(2000, height * 3)
                // Those built off screen sit above and below the list: clipped,
                // so they don't take the clicks meant for the tabs above (the
                // rounded mask hides them, but doesn't stop their input).
                clip: true

                touchpadScrollFactor: Config.options.interactions.scrolling.touchpadScrollFactor * 1.4
                mouseScrollFactor: Config.options.interactions.scrolling.mouseScrollFactor * 1.4

                property int lastResponseLength: 0
                onContentHeightChanged: {
                    if (atYEnd)
                        Qt.callLater(positionViewAtEnd);
                }
                onCountChanged: {
                    // Auto-scroll when new messages are added
                    if (atYEnd)
                        Qt.callLater(positionViewAtEnd);
                }

                add: null // Prevent function calls from being janky

                model: ScriptModel {
                    values: Ai.messageIDs.filter(id => {
                        const message = Ai.messageByID[id];
                        return message?.visibleToUser ?? true;
                    })
                }
                delegate: AiMessage {
                    required property var modelData
                    required property int index
                    messageIndex: Ai.messageIDs.indexOf(modelData)
                    messageData: {
                        Ai.messageByID[modelData];
                    }
                    messageInputField: root.inputField
                }
            }

            PagePlaceholder {
                z: 2
                shown: Ai.messageIDs.length === 0 && !root.historyOpen
                // The local configuration assistant: how to ask for answers it
                // gets right.
                readonly property bool configAssistant: (Ai.current?.usingConfigAssistant ?? Ai.usingConfigAssistant)
                    && (Config.options?.ai?.includeSystemContext ?? true)
                icon: configAssistant ? "developer_board" : "neurology"
                title: configAssistant ? Translation.tr("Config assistant") : "DAI"
                descriptionHorizontalAlignment: configAssistant ? Text.AlignHCenter : Text.AlignLeft
                description: configAssistant
                    ? Translation.tr("Your machine's config: shortcuts, modules, packages, settings.\n\nOne question, naming the thing:\n“shortcut for the launcher”\n“is tailscale enabled?”\n“all shortcuts”\n\nEnglish · Français · Deutsch · Tiếng Việt")
                    : Translation.tr("Type /model to switch models\nCtrl+T for a new tab, side by side\nCtrl+H for past conversations\nCtrl+O to expand sidebar\nCtrl+P to pin sidebar\nCtrl+D to detach sidebar")
                shape: MaterialShape.Shape.PixelCircle
            }

            ScrollToBottomButton {
                z: 3
                target: messageListView
            }

            Loader {
                id: historyLoader
                z: 4
                anchors.fill: parent
                active: root.historyOpen
                visible: active
                sourceComponent: ChatHistory {
                    onClosed: root.toggleHistory()
                }
                onLoaded: item.searchField.forceActiveFocus()
            }
        }

        DescriptionBox {
            text: root.suggestionList[suggestions.selectedIndex]?.description ?? ""
            showArrows: root.suggestionList.length > 1
        }

        FlowButtonGroup { // Suggestions
            id: suggestions
            visible: root.suggestionList.length > 0 && messageInputField.text.length > 0
            property int selectedIndex: 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                id: suggestionRepeater
                model: {
                    suggestions.selectedIndex = 0;
                    return root.suggestionList.slice(0, 10);
                }
                delegate: ApiCommandButton {
                    id: commandButton
                    colBackground: suggestions.selectedIndex === index ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer
                    bounce: false
                    contentItem: StyledText {
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.m3colors.m3onSurface
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.displayName ?? modelData.name
                    }

                    onHoveredChanged: {
                        if (commandButton.hovered) {
                            suggestions.selectedIndex = index;
                        }
                    }
                    onClicked: {
                        suggestions.acceptSuggestion(modelData.name);
                    }
                }
            }

            function acceptSuggestion(word) {
                const words = messageInputField.text.trim().split(/\s+/);
                if (words.length > 0) {
                    words[words.length - 1] = word;
                } else {
                    words.push(word);
                }
                const updatedText = words.join(" ") + " ";
                messageInputField.text = updatedText;
                messageInputField.cursorPosition = messageInputField.text.length;
                messageInputField.forceActiveFocus();
            }

            function acceptSelectedWord() {
                if (suggestions.selectedIndex >= 0 && suggestions.selectedIndex < suggestionRepeater.count) {
                    const word = root.suggestionList[suggestions.selectedIndex].name;
                    suggestions.acceptSuggestion(word);
                }
            }
        }

        // The trust ladder (Trust.qml): a step waiting for the user's OK
        // (Allow / Always / No), the steps done and said this turn, the
        // offer to stop asking about a kind.
        Rectangle {
            id: trustBar
            readonly property var chat: Ai.current ?? null
            readonly property var approval: trustBar.chat?.approval ?? null
            readonly property var told: trustBar.chat?.toldSteps ?? []
            readonly property var suggestion: trustBar.chat?.trustSuggestion ?? null
            Layout.fillWidth: true
            visible: trustBar.approval !== null || trustBar.told.length > 0 || trustBar.suggestion !== null
            implicitHeight: trustColumn.implicitHeight + 12
            radius: Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer
            ColumnLayout {
                id: trustColumn
                anchors.fill: parent
                anchors.margins: 6
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    visible: trustBar.approval !== null
                    spacing: 6
                    MaterialSymbol {
                        text: "front_hand"
                        iconSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: Translation.tr("DAI asks before: %1").arg((trustBar.approval?.server && trustBar.approval.server !== "desktop"
                            ? trustBar.approval.server + ": " : "") + String(trustBar.approval?.summary ?? ""))
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    DialogButton {
                        buttonText: Translation.tr("Allow")
                        onClicked: trustBar.chat?.approve(true)
                    }
                    // Never asked again for this kind (done, then said).
                    DialogButton {
                        visible: !!trustBar.approval?.class
                        buttonText: Translation.tr("Always")
                        onClicked: trustBar.chat?.approve(true, true)
                        StyledToolTip {
                            text: Translation.tr("Allow it and never ask again for this kind of step: DAI does it, then tells you (Settings > Privacy & trust > Trust to change it back)")
                        }
                    }
                    DialogButton {
                        buttonText: Translation.tr("No")
                        onClicked: trustBar.chat?.approve(false)
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: trustBar.told.length > 0
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: Translation.tr("Did: %1").arg(trustBar.told.map(t => t.summary).join(" · "))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSecondaryContainer
                    opacity: 0.8
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: trustBar.suggestion !== null
                    spacing: 6
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: Translation.tr("Stop asking before: %1?").arg(trustBar.suggestion?.summary ?? "")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    DialogButton {
                        buttonText: Translation.tr("Yes")
                        onClicked: trustBar.chat?.answerSuggestion(true)
                    }
                    DialogButton {
                        buttonText: Translation.tr("Keep asking")
                        onClicked: trustBar.chat?.answerSuggestion(false)
                    }
                }
            }
        }

        // The commands DAI left running in the background, each with its Stop.
        Rectangle {
            id: jobsBar
            readonly property var chat: Ai.current ?? null
            readonly property var jobs: jobsBar.chat?.jobs ?? []
            property real now: Date.now()
            Layout.fillWidth: true
            visible: jobsBar.jobs.length > 0
            implicitHeight: jobsColumn.implicitHeight + 12
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            onJobsChanged: jobsBar.now = Date.now()
            Timer {
                interval: 15000
                repeat: true
                running: jobsBar.visible && ObjectUtils.shown(jobsBar)
                triggeredOnStart: true
                onTriggered: jobsBar.now = Date.now()
            }
            function since(started) {
                const minutes = Math.floor(Math.max(0, jobsBar.now - started) / 60000);
                if (started <= 0 || minutes < 1) return Translation.tr("just started");
                return minutes < 60 ? Translation.tr("%1 min").arg(minutes)
                    : `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, "0")}`;
            }
            ColumnLayout {
                id: jobsColumn
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2
                Repeater {
                    model: ScriptModel {
                        values: jobsBar.jobs
                        objectProp: "id"
                    }
                    RowLayout {
                        id: jobRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        MaterialSymbol {
                            text: "hourglass_top"
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: jobRow.modelData.what
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            text: jobsBar.since(jobRow.modelData.started)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        DialogButton {
                            buttonText: Translation.tr("Stop")
                            onClicked: jobsBar.chat?.stopJob(jobRow.modelData.id)
                        }
                    }
                }
            }
        }

        Rectangle { // Input area
            id: inputWrapper
            property real spacing: 5
            Layout.fillWidth: true
            radius: Appearance.rounding.normal - root.padding
            color: Appearance.colors.colLayer2
            implicitHeight: Math.max(inputFieldRowLayout.implicitHeight + inputFieldRowLayout.anchors.topMargin + commandButtonsRow.implicitHeight + commandButtonsRow.anchors.bottomMargin + spacing, 45) + (attachedFileIndicator.implicitHeight + spacing + attachedFileIndicator.anchors.topMargin)
            clip: true

            Behavior on implicitHeight {
                animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
            }

            AttachedFileIndicator {
                id: attachedFileIndicator
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: visible ? 5 : 0
                }
                filePath: Ai.pendingFilePath
                onRemove: Ai.attachFile("")
            }

            RowLayout { // Input field and send button
                id: inputFieldRowLayout
                anchors {
                    bottom: commandButtonsRow.top
                    left: parent.left
                    right: parent.right
                    bottomMargin: 5
                }
                spacing: 0

                ScrollView {
                    id: inputScrollView
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(root.height * 3/5, messageInputField.height)
                    clip: true
                    ScrollBar.vertical.policy: ScrollBar.AsNeeded

                    StyledTextArea { // The actual TextArea (inside ScrollView to enable scrolling)
                        id: messageInputField
                        anchors.fill: parent
                        wrapMode: TextArea.Wrap
                        padding: 10
                        color: activeFocus ? Appearance.m3colors.m3onSurface : Appearance.m3colors.m3onSurfaceVariant
                        placeholderText: Translation.tr('Message the model... "%1" for commands').arg(root.commandPrefix)

                        background: null

                        onTextChanged: {
                            // Handle suggestions
                            if (messageInputField.text.length === 0) {
                                root.suggestionQuery = "";
                                root.suggestionList = [];
                                return;
                            } else if (messageInputField.text.startsWith(`${root.commandPrefix}model`)) {
                                root.suggestionList = root.fuzzySuggestions("model", Ai.modelList, (target, prefix) => ({
                                    name: prefix + target,
                                    displayName: `${Ai.models[target].name}`,
                                    description: `${Ai.models[target].description}`
                                }));
                            } else if (messageInputField.text.startsWith(`${root.commandPrefix}prompt`)) {
                                root.suggestionList = root.fuzzySuggestions("prompt", Ai.promptFiles, (target, prefix) => ({
                                    name: prefix + target,
                                    displayName: `${FileUtils.trimFileExt(FileUtils.fileNameForPath(target))}`,
                                    description: Translation.tr("Load prompt from %1").arg(target)
                                }));
                            } else if (messageInputField.text.startsWith(`${root.commandPrefix}save`)) {
                                root.suggestionList = root.fuzzySuggestions("save", Ai.savedChats, (target, prefix) => {
                                    const chatName = FileUtils.trimFileExt(FileUtils.fileNameForPath(target)).trim();
                                    return {
                                        name: prefix + chatName,
                                        displayName: `${chatName}`,
                                        description: Translation.tr("Save chat to %1").arg(chatName)
                                    };
                                });
                            } else if (messageInputField.text.startsWith(`${root.commandPrefix}load`)) {
                                root.suggestionList = root.fuzzySuggestions("load", Ai.savedChats, (target, prefix) => {
                                    const chatName = FileUtils.trimFileExt(FileUtils.fileNameForPath(target)).trim();
                                    return {
                                        name: prefix + chatName,
                                        displayName: `${chatName}`,
                                        description: Translation.tr(`Load chat from %1`).arg(target)
                                    };
                                });
                            } else if (messageInputField.text.startsWith(`${root.commandPrefix}tool`)) {
                                root.suggestionList = root.fuzzySuggestions("tool", Ai.availableTools, (target, prefix) => ({
                                    name: prefix + target,
                                    displayName: target,
                                    description: Ai.toolDescriptions[target]
                                }));
                            } else if (messageInputField.text.startsWith(root.commandPrefix)) {
                                root.suggestionQuery = messageInputField.text;
                                root.suggestionList = root.allCommands.filter(cmd => cmd.name.startsWith(messageInputField.text.substring(1))).map(cmd => {
                                    return {
                                        name: `${root.commandPrefix}${cmd.name}`,
                                        description: `${cmd.description}`
                                    };
                                });
                            }
                        }

                        function accept() {
                            root.handleInput(text);
                            text = "";
                        }

                        Keys.onPressed: event => {
                            if (GlobalStates.sidebarLeftKey(event)) {
                                event.accepted = true;
                                return;
                            }
                            if (root.tabKey(event)) {
                                event.accepted = true;
                                return;
                            }
                            if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_H) {
                                root.toggleHistory();
                                event.accepted = true;
                                return;
                            }
                            if (event.key === Qt.Key_Tab) {
                                suggestions.acceptSelectedWord();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up && suggestions.visible) {
                                suggestions.selectedIndex = Math.max(0, suggestions.selectedIndex - 1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Down && suggestions.visible) {
                                suggestions.selectedIndex = Math.min(root.suggestionList.length - 1, suggestions.selectedIndex + 1);
                                event.accepted = true;
                            } else if ((event.key === Qt.Key_Enter || event.key === Qt.Key_Return)) {
                                if (event.modifiers & Qt.ShiftModifier) {
                                    // Insert newline
                                    messageInputField.insert(messageInputField.cursorPosition, "\n");
                                    event.accepted = true;
                                } else {
                                    // Accept text
                                    const inputText = messageInputField.text;
                                    messageInputField.clear();
                                    root.handleInput(inputText);
                                    event.accepted = true;
                                }
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
                                // Intercept Ctrl+V to handle image/file pasting
                                if (event.modifiers & Qt.ShiftModifier) {
                                    // Let Shift+Ctrl+V = plain paste
                                    messageInputField.text += Quickshell.clipboardText;
                                    event.accepted = true;
                                    return;
                                }
                                // An image or a file is attached, text pasted
                                event.accepted = attacher.paste(messageInputField);
                            } else if (event.key === Qt.Key_Escape) {
                                // Esc to detach file
                                if (Ai.pendingFilePath.length > 0) {
                                    Ai.attachFile("");
                                    event.accepted = true;
                                } else {
                                    event.accepted = false;
                                }
                            }
                        }
                    }
                }
                RippleButton { // Send button; stops the answer being written when there's nothing to send
                    id: sendButton
                    readonly property bool stopMode: Ai.responding && messageInputField.text.length === 0
                    Layout.alignment: Qt.AlignBottom
                    Layout.rightMargin: 5
                    implicitWidth: 40
                    implicitHeight: 40
                    buttonRadius: Appearance.rounding.small
                    enabled: messageInputField.text.length > 0 || stopMode
                    toggled: enabled

                    MouseArea {
                        hoverEnabled: true
                        anchors.fill: parent
                        cursorShape: sendButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (sendButton.stopMode) {
                                Ai.stopResponse();
                                return;
                            }
                            const inputText = messageInputField.text;
                            root.handleInput(inputText);
                            messageInputField.clear();
                        }
                    }

                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        iconSize: 22
                        color: sendButton.enabled ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer2Disabled
                        text: sendButton.stopMode ? "stop" : "arrow_upward"
                    }
                }
            }

            RowLayout { // Controls
                id: commandButtonsRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                anchors.leftMargin: 10
                anchors.rightMargin: 5
                spacing: 4

                property var commandsShown: [
                    {
                        name: "",
                        sendDirectly: false,
                        dontAddSpace: true
                    },
                    {
                        name: "help",
                        sendDirectly: true
                    },
                    {
                        name: "clear",
                        sendDirectly: true
                    },
                ]

                ApiInputBoxIndicator {
                    // Model indicator
                    icon: "api"
                    // A conversation of the bubble talks with DAI (AiChatSession.talksToDai).
                    readonly property string modelName: Ai.models[Ai.current?.modelId ?? Ai.currentModelId]?.name ?? ""
                    text: modelName
                    tooltipText: Translation.tr("Current model: %1\nSet it with %2model MODEL").arg(modelName).arg(root.commandPrefix)
                }

                ApiInputBoxIndicator {
                    // Tool indicator (no tools without a model)
                    visible: !(Ai.current?.usingConfigAssistant ?? Ai.usingConfigAssistant)
                    icon: "service_toolbox"
                    text: Ai.currentTool.charAt(0).toUpperCase() + Ai.currentTool.slice(1)
                    tooltipText: Translation.tr("Current tool: %1\nSet it with %2tool TOOL").arg(Ai.currentTool).arg(root.commandPrefix)
                }

                ApiInputBoxIndicator {
                    // What the configuration assistant answers without the model
                    visible: ConfigAssistant.ready && (Ai.current?.usingConfigAssistant ?? Ai.usingConfigAssistant)
                    icon: "help"
                    tooltipText: ConfigAssistant.ready ? ConfigAssistant.helpText(ConfigAssistant.uiLang(), true) : ""
                }

                Item {
                    Layout.fillWidth: true
                }

                ButtonGroup {
                    // Command buttons
                    padding: 0

                    Repeater {
                        // Command buttons
                        model: commandButtonsRow.commandsShown
                        delegate: ApiCommandButton {
                            property string commandRepresentation: `${root.commandPrefix}${modelData.name}`
                            buttonText: commandRepresentation
                            downAction: () => {
                                if (modelData.sendDirectly) {
                                    root.handleInput(commandRepresentation);
                                } else {
                                    messageInputField.text = commandRepresentation + (modelData.dontAddSpace ? "" : " ");
                                    messageInputField.cursorPosition = messageInputField.text.length;
                                    messageInputField.forceActiveFocus();
                                }
                                if (modelData.name === "clear") {
                                    messageInputField.text = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
