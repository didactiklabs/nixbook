pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The to-do page: a field to add a task, then one list, the deadlines first,
 * what is done folded at its end. The rows are the Tasks window's (TaskRow:
 * the checkbox, delete on hover with Undo); a click opens the task there.
 */
Item {
    id: root
    property bool showDone: false
    property var due: null

    readonly property var open: {
        const time = t => t.due ? t.due.getTime() : Infinity;
        // By deadline, else in the lists' own order.
        return Todo.list.filter(t => !t.done).map((t, i) => ({ t, i }))
            .sort((a, b) => time(a.t) === time(b.t) ? a.i - b.i : time(a.t) - time(b.t)).map(x => x.t);
    }
    readonly property var done: Todo.list.filter(t => t.done)
    readonly property bool severalLists: new Set(Todo.list.map(t => t.listId)).size > 1

    onFocusChanged: if (focus) addField.forceActiveFocus()

    function add() {
        const text = addField.text.trim();
        if (text.length === 0) return;
        Todo.addTask(text, root.due ? { due: root.due } : {});
        addField.text = "";
        root.due = null;
        taskList.positionViewAtBeginning();
    }

    // The panel opened on this page, or this tab chosen (SidebarTabs.qml).
    function startTyping() {
        addField.forceActiveFocus();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            ToolbarTextField {
                id: addField
                Layout.fillWidth: true
                Layout.fillHeight: false
                implicitHeight: 40
                leftPadding: 16
                colBackground: Appearance.colors.colLayer2
                placeholderText: Translation.tr("Add a task…")
                onAccepted: root.add()
                Keys.onEscapePressed: event => {
                    // First what is being written, then the panel.
                    if (text.length === 0) { event.accepted = false; return; }
                    text = "";
                    root.due = null;
                }
            }
            RippleButton {
                visible: addField.text.trim().length > 0
                implicitWidth: 40
                implicitHeight: 40
                buttonRadius: Appearance.rounding.full
                toggled: true
                onClicked: root.add()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "add"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnPrimary
                }
                StyledToolTip { text: Translation.tr("Add task") }
            }
            // The accounts (nixbook-accounts): add one, or sync the tasks now.
            AccountsButton { size: 36 }
        }
        // For when, once something is written.
        DueChips {
            Layout.fillWidth: true
            visible: addField.text.trim().length > 0
            due: root.due
            onDueEdited: due => root.due = due
        }

        StyledListView {
            id: taskList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            popin: false
            animateAppearance: false
            model: ScriptModel {
                values: [...root.open, ...(root.done.length > 0 ? ["done"] : []), ...(root.showDone ? root.done : [])]
            }
            delegate: Loader {
                id: entry
                required property var modelData
                width: ListView.view?.width ?? 0
                sourceComponent: modelData === "done" ? doneHeader : taskRow
                Component {
                    id: taskRow
                    TaskRow {
                        task: entry.modelData
                        showList: root.severalLists
                        onClicked: {
                            GlobalStates.openTasksPanel(entry.modelData.id);
                            GlobalStates.sidebarRightOpen = false;
                        }
                    }
                }
                Component {
                    id: doneHeader
                    RippleButton {
                        implicitHeight: 36
                        buttonRadius: Appearance.rounding.full
                        colBackground: "transparent"
                        onClicked: root.showDone = !root.showDone
                        contentItem: RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            spacing: 8
                            MaterialSymbol {
                                text: root.showDone ? "keyboard_arrow_down" : "chevron_right"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: Translation.tr("Done (%1)").arg(root.done.length)
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: root.open.length === 0 && !root.showDone
                text: Translation.tr("Nothing to do")
                color: Appearance.colors.colSubtext
            }
        }
    }
}
