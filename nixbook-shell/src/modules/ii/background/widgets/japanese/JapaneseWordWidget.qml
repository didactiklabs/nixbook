import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets

// A Japanese word to learn (services/JapaneseWords.qml): written at the
// interface's level (romaji, kana, kanji with furigana above, kanji), you
// recall what it means, Show tells you, and Again / Know it schedule when it
// comes back. "Practise with DAI" starts a conversation using your words.
AbstractBackgroundWidget {
    id: root
    configEntryName: "japaneseWord"
    hoverEnabled: true

    implicitWidth: 300
    implicitHeight: 264

    readonly property var word: JapaneseWords.current
    readonly property var shown: JapaneseWords.display(root.word)
    // Shown: the meaning (and at level 4 the reading) after Show.
    property bool revealed: false
    onWordChanged: root.revealed = false
    readonly property bool practiceOn: (Config.options?.policies?.ai ?? 1) === 1 && Ai.models["claude"] !== undefined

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
            anchors { fill: parent; margins: 16 }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: "school"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Japanese word")
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    color: Appearance.colors.colOnPrimaryContainer
                }
                StyledText {
                    visible: root.word !== null
                    text: JapaneseWords.currentKind === "new" ? Translation.tr("New") : Translation.tr("Review")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colPrimary
                }
            }

            // The word: its reading above (furigana), the romaji or kana under.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                visible: root.word !== null

                Item { Layout.fillHeight: true }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.shown.ruby
                    visible: text.length > 0
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.shown.main
                    font.pixelSize: 44
                    font.weight: Font.Medium
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    // At level 4 the reading waits for Show.
                    text: JapaneseWords.level === 4 ? (root.revealed ? `${root.word?.r ?? ""} · ${root.word?.ro ?? ""}` : "") : root.shown.sub
                    visible: text.length > 0
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    horizontalAlignment: Text.AlignHCenter
                    visible: root.revealed
                    text: (root.word?.m ?? "") + (root.word?.p ? `  (${Translation.tr(root.word.p)})` : "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnPrimaryContainer
                }
                Item { Layout.fillHeight: true }
            }

            // Nothing left today
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.word === null
                spacing: 4
                Item { Layout.fillHeight: true }
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: JapaneseWords.ready ? "task_alt" : "hourglass_empty"
                    iconSize: 36
                    color: Appearance.colors.colOnPrimaryContainer
                    opacity: 0.6
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: JapaneseWords.ready ? Translation.tr("That's all for today") : Translation.tr("Loading the words…")
                    color: Appearance.colors.colOnPrimaryContainer
                    opacity: 0.8
                }
                Item { Layout.fillHeight: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: root.word !== null

                WordButton {
                    visible: !root.revealed
                    Layout.fillWidth: true
                    primary: true
                    symbol: "visibility"
                    label: Translation.tr("Show")
                    onActivated: root.revealed = true
                }
                WordButton {
                    visible: root.revealed
                    Layout.fillWidth: true
                    symbol: "replay"
                    label: Translation.tr("Again")
                    onActivated: JapaneseWords.again()
                }
                WordButton {
                    visible: root.revealed
                    Layout.fillWidth: true
                    primary: true
                    symbol: "check"
                    label: Translation.tr("Know it")
                    onActivated: JapaneseWords.know()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("%1 learning · %2 known").arg(JapaneseWords.counts.learning).arg(JapaneseWords.counts.known)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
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
                        text: Translation.tr("Practise Japanese with DAI, using your words")
                    }
                }
            }
        }
    }

    component WordButton: RippleButton {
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
