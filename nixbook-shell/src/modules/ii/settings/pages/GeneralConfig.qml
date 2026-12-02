import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

ContentPage {
    id: page
    forceWidth: true

    function goTo(term) {
        const t = term.toLowerCase().trim()

        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                let child = rootItem.children[i]
                if (child.title && child.title.toLowerCase().includes(t)) {
                    return child
                }
            }

            for (let i = 0; i < rootItem.children.length; i++) {
                let found = findTarget(rootItem.children[i])
                if (found) return found
            }
            return null
        }

        let target = findTarget(mainLayout)
        if (target) {
            let pos = target.mapToItem(mainLayout, 0, 0)
            page.contentY = Math.max(0, pos.y - 0)
        }
    }
    
    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "nest_clock_farsight_analog"
            shape: MaterialShape.Shape.Bun
            title: Translation.tr("Time")

            Rectangle {
                id: previewCard
                Layout.fillWidth: true
                implicitHeight: 180
                radius: Appearance.rounding.normal
                clip: true

                gradient: Gradient { // I didn't like how it turned out but in case I regret it 
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Appearance.colors.colLayer1  }
                    GradientStop { position: 0.6; color: Appearance.colors.colLayer1  }
                    GradientStop { position: 1.0; color: Appearance.colors.colLayer1  }
                }

                property date now: new Date()

                Timer {
                    interval: Config.options.time.secondPrecision ? 1000 : 15000
                    // The page outlives the Settings window: tick only while shown.
                    running: ObjectUtils.shown(previewCard)
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: previewCard.now = new Date()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 16

                    ColumnLayout {
                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: 42
                            font.letterSpacing: 1
                            font.features: { "tnum": 1 }
                            font.weight: Font.Medium
                            color: Appearance.colors.colPrimary
                            text: {
                                const fmt = Config.options.time.format;
                                if (Config.options.time.secondPrecision) {
                                    if (fmt === "hh:mm") return Qt.formatTime(previewCard.now, "hh:mm:ss");
                                    if (fmt === "h:mm ap") return Qt.formatTime(previewCard.now, "h:mm:ss ap");
                                    if (fmt === "h:mm AP") return Qt.formatTime(previewCard.now, "h:mm:ss AP");
                                }
                                return Qt.formatTime(previewCard.now, fmt);
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: DateTime.longDate
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: 32
                            font.weight: Font.Normal
                            opacity: 0.6
                            color: Appearance.colors.colPrimary
                        }
                    }

                    AndroidClock {
                        Layout.rightMargin: 6
                        width: 130
                        height: 130
                        backgroundColor: Appearance.colors.colPrimaryContainer
                        handColor:       Appearance.colors.colPrimary
                        centerDotColor:  Appearance.colors.colPrimary
                    }
                }
            }

            GroupedList {
                Layout.topMargin: -2
                ConfigSelectionArray {
                    configKey: "time.format";
                    enabled: !nixManaged;
                    text: Translation.tr("Format")
                    icon: "schedule"
                    currentValue: Config.options.time.format
                    onSelected: newValue => {
                        Config.options.time.format = newValue;
                    }
                    options: [
                        { displayName: Translation.tr("24h"), value: "hh:mm" },
                        { displayName: Translation.tr("12h am/pm"), value: "h:mm ap" },
                        { displayName: Translation.tr("12h AM/PM"), value: "h:mm AP" }
                    ]
                }
                ConfigSwitch {
                    configKey: "time.secondPrecision";
                    enabled: !nixManaged;
                    buttonIcon: "pace"
                    text: Translation.tr("Second precision")
                    checked: Config.options.time.secondPrecision
                    onCheckedChanged: {
                        Config.options.time.secondPrecision = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "time.showDate";
                    enabled: !nixManaged;
                    buttonIcon: "date_range"
                    text: Translation.tr("Show date")
                    checked: Config.options.time.showDate
                    onCheckedChanged: {
                        Config.options.time.showDate = checked;
                    }
                }
                ConfigTextArea {
                    configKey: "time.format";
                    enabled: !nixManaged;
                    Layout.fillWidth: true
                    buttonIcon: "scoreboard"
                    text: Translation.tr("Clock String Format")
                    placeholderText: Translation.tr("Clock String Format")
                    value: Config.options.time.format
                    onValueChanged: {
                        Config.options.time.format = value;
                    }
                }
                
                ConfigTextArea {
                    configKey: "time.dateFormat";
                    enabled: !nixManaged;
                    Layout.fillWidth: true
                    buttonIcon: "calendar_month"
                    text: Translation.tr("Date String Format")
                    placeholderText: Translation.tr("Date String Format")
                    value: Config .options.time.dateFormat
                    onValueChanged: {
                        Config.options.time.dateFormat = value;
                    }
                }
            }
        }

        ContentSection {
            icon: "battery_android_full"
            shape: MaterialShape.Shape.SemiCircle
            title: Translation.tr("Battery")
            shown: Battery.available

            GroupedList {
                ConfigRow {
                    uniform: true
                    ConfigSpinBox {
                        configKey: "battery.low";
                        enabled: !nixManaged;
                        icon: "warning"
                        text: Translation.tr("Low warning")
                        value: Config.options.battery.low
                        from: 0
                        to: 100
                        stepSize: 5
                        onValueChanged: {
                            Config.options.battery.low = value;
                        }
                    }
                    ConfigSpinBox {
                        configKey: "battery.critical";
                        enabled: !nixManaged;
                        icon: "dangerous"
                        text: Translation.tr("Critical warning")
                        value: Config.options.battery.critical
                        from: 0
                        to: 100
                        stepSize: 5
                        onValueChanged: {
                            Config.options.battery.critical = value;
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "battery.automaticSuspend";
                        enabled: !nixManaged;
                        buttonIcon: "pause"
                        text: Translation.tr("Automatic suspend")
                        checked: Config.options.battery.automaticSuspend
                        onCheckedChanged: {
                            Config.options.battery.automaticSuspend = checked;
                        }
                    }
                    ConfigSpinBox {
                        configKey: "battery.suspend";
                        enabled: (Config.options.battery.automaticSuspend) && !nixManaged
                        text: Translation.tr("at")
                        value: Config.options.battery.suspend
                        from: 0
                        to: 100
                        stepSize: 5
                        onValueChanged: {
                            Config.options.battery.suspend = value;
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSpinBox {
                        configKey: "battery.full";
                        enabled: !nixManaged;
                        icon: "charger"
                        text: Translation.tr("Full warning")
                        value: Config.options.battery.full
                        from: 0
                        to: 101
                        stepSize: 5
                        onValueChanged: {
                            Config.options.battery.full = value;
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "language_japanese_kana"
            shape: MaterialShape.Shape.Gem
            title: Translation.tr("Language")

            GroupedList {
                ConfigComboBox {
                    configKey: "language.ui";
                    enabled: !nixManaged;
                    Layout.fillWidth: true
                    buttonIcon: "language"
                    text: Translation.tr("Interface Language")
                    fieldWidth: 240
                    model: [
                        { displayName: Translation.tr("Auto (System)"), value: "auto" },
                        ...Translation.allAvailableLanguages.map(lang => ({ displayName: lang, value: lang }))
                    ]
                    currentValue: Config.options.language.ui
                    onSelected: newValue => {
                        Config.options.language.ui = newValue;
                    }
                }

                ColumnLayout {
                    id: translationCol
                    Layout.fillWidth: true
                    spacing: 8

                    ConfigTextArea {
                        configKey: "language.ui";
                        enabled: !nixManaged;
                        id: localeField
                        Layout.fillWidth: true
                        buttonIcon: "translate"
                        text: Translation.tr("Locale code")
                        placeholderText: Translation.tr("e.g. fr_FR, de_DE, zh_CN...")
                        value: Config.options.language.ui === "auto" ? Qt.locale().name : Config.options.language.ui
                    }
                }

                // Learning Japanese: every menu in Japanese, with how to read
                // it in small romaji under it where there is room
                // (ReadingText; the bar and chips: their tooltips and the
                // reading strip below).
                ConfigSwitch {
                    configKey: "language.japanese.enable";
                    enabled: !nixManaged;
                    buttonIcon: "school"
                    text: Translation.tr("Interface in Japanese")
                    checked: Config.options.language.japanese.enable
                    onCheckedChanged: {
                        Config.options.language.japanese.enable = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "language.japanese.romaji";
                    shown: Config.options.language.japanese.enable
                    enabled: !nixManaged;
                    buttonIcon: "text_fields"
                    text: Translation.tr("Romaji under the Japanese")
                    checked: Config.options.language.japanese.romaji
                    onCheckedChanged: {
                        Config.options.language.japanese.romaji = checked;
                    }
                }
                StyledText {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                    text: Translation.tr("The whole interface in Japanese, in place of the interface language, with how to read it in small romaji under the text where there is room. Mod+Shift+J or the あ button shows your language for a moment.")
                }
                // Japanese in Anki (services/Anki.qml, with anki.enable in
                // Settings > Apps & accounts > Anki): the deck the kana and
                // DAI's words go into, and DAI's practice reads. Only while
                // the interface is in Japanese: Anki is otherwise about any
                // subject.
                ConfigTextArea {
                    configKey: "language.japanese.ankiDeck";
                    shown: Config.options.anki.enable && Translation.japaneseOn
                    enabled: !nixManaged;
                    id: ankiDeckField
                    Layout.fillWidth: true
                    fieldWidth: 220
                    buttonIcon: "style"
                    text: Translation.tr("Anki deck for Japanese")
                    placeholderText: "Japanese"
                    value: Config.options.language.japanese.ankiDeck
                    onValueChanged: ankiDeckTimer.restart()
                    Timer {
                        id: ankiDeckTimer
                        interval: 600
                        onTriggered: Config.options.language.japanese.ankiDeck = ankiDeckField.value.trim()
                    }
                }
                // Learning to read (the add-on's japanese.py): the help on
                // word cards, and the decks made from them.
                ConfigSwitch {
                    configKey: "language.japanese.readingHelp";
                    shown: Config.options.anki.enable && Translation.japaneseOn
                    enabled: !nixManaged;
                    buttonIcon: "menu_book"
                    text: Translation.tr("Reading help on Anki cards")
                    checked: Config.options.language.japanese.readingHelp
                    onCheckedChanged: Config.options.language.japanese.readingHelp = checked
                    StyledToolTip {
                        text: Translation.tr("Romaji over the kana and readings over the kanji you don't know yet, on Kaishi's and DAI's cards; each goes once its kana or Kanji card is learnt")
                    }
                }
                ConfigSwitch {
                    configKey: "language.japanese.practiceDecks";
                    shown: Config.options.anki.enable && Translation.japaneseOn
                    enabled: !nixManaged;
                    buttonIcon: "auto_stories"
                    text: Translation.tr("Kana words and Kanji decks from my cards")
                    checked: Config.options.language.japanese.practiceDecks
                    onCheckedChanged: Config.options.language.japanese.practiceDecks = checked
                    StyledToolTip {
                        text: Translation.tr("Words you can already read in kana, and the kanji of the words you have started, made into decks under your Japanese deck")
                    }
                }
                ConfigRow {
                    shown: Config.options.anki.enable && Translation.japaneseOn
                    uniform: true
                    RippleButtonWithIcon {
                        Layout.fillWidth: true
                        buttonRadius: Appearance.rounding.normal
                        materialIcon: "translate"
                        mainText: Translation.tr("Add the kana deck to Anki")
                        onClicked: Anki.addKanaDeck(msg => kanaMessage.text = msg)
                    }
                }
                // Decks with audio, added in a click (Anki.offers): a GitHub
                // release downloaded, or AnkiWeb's page opened in the browser
                // and its download imported.
                // One item: GroupedList puts each of its items in a row of its
                // own, and a Repeater's delegates would land outside any row.
                ColumnLayout {
                    property bool shown: Config.options.anki.enable && Translation.japaneseOn
                    visible: shown
                    Layout.fillWidth: true
                    spacing: 4
                Repeater {
                    model: Anki.offers
                    delegate: ColumnLayout {
                        id: offerRow
                        required property var modelData
                        readonly property bool busy: Anki.working?.id === modelData.id
                        readonly property bool added: Anki.offerAdded(modelData.id)
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        spacing: 2
                        // The name and the button on one line; what it holds
                        // under them, wrapped to the whole width.
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: offerRow.modelData.name
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            RippleButtonWithIcon {
                                buttonRadius: Appearance.rounding.normal
                                enabled: offerRow.busy ? Anki.working.phase !== "import" : Anki.working === null
                                materialIcon: offerRow.busy ? "close" : offerRow.added ? "check" : offerRow.modelData.repo ? "download" : "open_in_new"
                                mainText: offerRow.busy ? Translation.tr("Cancel") : offerRow.added ? Translation.tr("Added") : Translation.tr("Add")
                                onClicked: offerRow.busy ? Anki.cancelOffer() : Anki.getOffer(offerRow.modelData.id)
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 6
                            wrapMode: Text.Wrap
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                            text: {
                                const w = Anki.working;
                                if (offerRow.busy && w.phase === "download")
                                    return w.total > 0 ? Translation.tr("Downloading… %1%").arg(Math.floor(100 * w.done / w.total)) : Translation.tr("Downloading…");
                                if (offerRow.busy && w.phase === "browser")
                                    return Translation.tr("Press Download on the page that opened: it is added when it lands in Downloads");
                                if (offerRow.busy) return Translation.tr("Importing…");
                                return Anki.offerMessages[offerRow.modelData.id] || offerRow.modelData.what;
                            }
                        }
                    }
                }
                }
                StyledText {
                    id: kanaMessage
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.fillWidth: true
                    // `shown`: GroupedList hides a row by it, not by `visible`.
                    property bool shown: text.length > 0 && Config.options.anki.enable && Translation.japaneseOn
                    visible: shown
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                StyledText {
                    property bool shown: Translation.japaneseOn
                    visible: shown
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                    text: Config.options.anki.enable
                        ? Translation.tr("The kana deck (hiragana, then katakana, in the order they are taught) and DAI's new words go into this deck; DAI's practice uses its cards.")
                        : Translation.tr("To learn with flashcards, turn on Anki in Settings > Apps & accounts.")
                }
            }
        }

        ContentSection {
            icon: "work_alert"
            shape: MaterialShape.Shape.PuffyDiamond
            title: Translation.tr("Work safety")
            GroupedList {
                ConfigSwitch {
                    configKey: "workSafety.enable.clipboard";
                    enabled: !nixManaged;
                    buttonIcon: "assignment"
                    text: Translation.tr("Hide clipboard images copied from sussy sources")
                    checked: Config.options.workSafety.enable.clipboard
                    onCheckedChanged: {
                        Config.options.workSafety.enable.clipboard = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "workSafety.enable.wallpaper";
                    enabled: !nixManaged;
                    buttonIcon: "wallpaper"
                    text: Translation.tr("Hide sussy/anime wallpapers")
                    checked: Config.options.workSafety.enable.wallpaper
                    onCheckedChanged: {
                        Config.options.workSafety.enable.wallpaper = checked;
                    }
                }
            }
        }
    }
}
