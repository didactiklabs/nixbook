import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets

// Anki on the desktop (services/Anki.qml): today's new, learning and due
// cards of anki.deck, Study to review them in Anki (opened first when
// closed); while learning Japanese also Add the kana (while that deck isn't
// there) and Practise with DAI. Anki keeps the schedule.
AbstractBackgroundWidget {
    id: root
    configEntryName: "anki"
    hoverEnabled: true

    implicitWidth: 300
    // Taller by what its text needs while Japanese has its romaji
    // (Translation.roomFor); 220 otherwise.
    implicitHeight: Translation.roomFor(220, widgetContent.implicitHeight + 32)

    readonly property var counts: Anki.counts
    readonly property int total: root.counts["new"] + root.counts.learn + root.counts.review
    readonly property bool practiceOn: Anki.learningJapanese && (Config.options?.policies?.ai ?? 1) === 1 && Ai.models["claude"] !== undefined
    property string message: ""

    // Polled while on screen.
    onDesktopVisibleChanged: Anki.watch(root, root.desktopVisible)
    Component.onCompleted: Anki.watch(root, root.desktopVisible)
    Component.onDestruction: Anki.watch(root, false)

    Timer {
        id: messageTimer
        interval: 6000
        onTriggered: root.message = ""
    }
    function say(text) {
        root.message = text;
        messageTimer.restart();
    }

    WidgetShadow {
        target: card
        visible: Config.options.background.widgets.shadow
    }
    WidgetOutline {
        target: card
    }

    Rectangle {
        id: card
        anchors.fill: parent
        color: Appearance.colors.colWidgetCard
        radius: Appearance.rounding?.verylarge ?? 30

        FastBlurred {
            anchors.fill: parent
            blurSource: root.wallpaperItem
            cardRadius: card.radius
            tint: Appearance.colors.colLayer1
            tintOpacity: 0.55
            trackX: root.x
            trackY: root.y
            visible: Config.options.background.widgets.blurWidgets
        }

        ColumnLayout {
            id: widgetContent
            anchors { fill: parent; margins: 16 }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: "style"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    text: "Anki"
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnPrimaryContainer
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: Anki.deck || Translation.tr("All decks")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                // Sync with AnkiWeb (signed in: Settings > Apps & accounts > Anki).
                RippleButton {
                    visible: Anki.connected && Anki.signedIn
                    implicitWidth: 26
                    implicitHeight: 26
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    releaseAction: () => { if (!Anki.syncing) Anki.syncNow(err => root.say(err ? Translation.tr("Sync failed: %1").arg(Anki.errorText(err)) : Translation.tr("Synced"))) }
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        text: "sync"
                        iconSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colPrimary
                        RotationAnimation on rotation {
                            running: Anki.syncing
                            from: 0; to: 360; duration: 1000; loops: Animation.Infinite
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Sync with AnkiWeb (%1)").arg(Anki.account?.user ?? "")
                    }
                }
            }

            // Today's cards: new, learning, due (Anki's colours).
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: Anki.connected && Anki.counts.found
                spacing: 4
                CountColumn { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.counts["new"]; label: Translation.tr("New"); tone: "#4a90e2" }
                CountColumn { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.counts.learn; label: Translation.tr("Learning"); tone: "#e05d5d" }
                CountColumn { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.counts.review; label: Translation.tr("Due"); tone: "#4caf50" }
            }

            // Closed, not installed, or no deck yet.
            StyledText {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !(Anki.connected && Anki.counts.found)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                color: Appearance.colors.colOnPrimaryContainer
                opacity: 0.85
                text: root.message || (!Anki.enabled ? Translation.tr("Turn on Anki in Settings > Apps & accounts")
                    : Anki.installed === false ? Translation.tr("Anki isn't installed")
                    : Anki.starting ? Translation.tr("Opening Anki…")
                    : !Anki.connected && Anki.windowOpen && !Anki.starting ? Translation.tr("Anki is open without its AnkiConnect add-on (code 2055492159)")
                    : !Anki.connected ? Translation.tr("Anki isn't open")
                    : Anki.learningJapanese && !Anki.kanaDeckExists ? Translation.tr("No cards in this deck yet: start with the kana")
                    : Translation.tr("No cards in this deck yet"))
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.message.length > 0 && Anki.connected && Anki.counts.found
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                text: root.message
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: Anki.enabled && Anki.installed !== false

                WidgetButton {
                    visible: Anki.connected && Anki.learningJapanese && !Anki.kanaDeckExists
                    Layout.fillWidth: true
                    primary: !Anki.counts.found
                    symbol: "translate"
                    label: Translation.tr("Add the kana")
                    onActivated: Anki.addKanaDeck(msg => root.say(msg))
                }
                WidgetButton {
                    visible: !Anki.connected || Anki.counts.found
                    Layout.fillWidth: true
                    primary: true
                    symbol: Anki.connected ? "school" : "open_in_new"
                    label: !Anki.connected ? Translation.tr("Open Anki")
                        : root.total > 0 ? Translation.tr("Study") : Translation.tr("Done for today")
                    onActivated: Anki.connected ? Anki.study() : Anki.open()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Item { Layout.fillWidth: true }
                RippleButton {
                    visible: root.practiceOn
                    implicitHeight: 26
                    implicitWidth: practiceRow.implicitWidth + 16
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    releaseAction: () => Ai.startJapanesePractice()
                    contentItem: RowLayout {
                        id: practiceRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialSymbol {
                            text: "forum"
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            text: Translation.tr("Practise")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colPrimary
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Practise Japanese with DAI, using your Anki cards")
                    }
                }
            }
        }
    }

    component CountColumn: Item {
        id: cc
        property int value: 0
        property string label: ""
        property color tone: "white"
        implicitHeight: countText.implicitHeight + countLabel.implicitHeight
        implicitWidth: Math.max(countText.implicitWidth, countLabel.implicitWidth)
        StyledText {
            id: countText
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: countLabel.top
            text: String(cc.value)
            font.pixelSize: 34
            font.weight: Font.Medium
            color: cc.value > 0 ? cc.tone : Appearance.colors.colSubtext
        }
        StyledText {
            id: countLabel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            text: cc.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }

    component WidgetButton: RippleButton {
        id: wb
        property string symbol: ""
        property string label: ""
        property bool primary: false
        signal activated()
        implicitHeight: 34
        buttonRadius: Appearance.rounding.full
        colBackground: wb.primary ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
        colBackgroundHover: wb.primary ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
        colRipple: wb.primary ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2Active
        releaseAction: () => wb.activated()
        contentItem: RowLayout {
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                text: wb.symbol
                iconSize: Appearance.font.pixelSize.normal
                color: wb.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
            }
            StyledText {
                text: wb.label
                font.weight: Font.DemiBold
                color: wb.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
            }
        }
    }
}
