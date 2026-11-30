pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Singleton {
    id: root

    property var translations: ({})
    property var generatedTranslations: ({})
    property var availableLanguages: ["en_US"]
    property var availableGeneratedLanguages: []
    // ja_JP@reading (the romaji under Japanese text) isn't a language of its
    // own.
    property var allAvailableLanguages: {
        const combined = new Set([...root.availableLanguages, ...root.availableGeneratedLanguages]);
        return Array.from(combined).filter(l => l.indexOf("@") < 0).sort();
    }
    // Learning Japanese (language.japanese.enable): the interface in Japanese
    // (ja_JP.json, every string within the English's width), with how to
    // read any Japanese text in small romaji under it (language.japanese
    // .romaji; StyledText asks readingFor()).
    readonly property bool japaneseOn: Config?.options.language.japanese?.enable ?? false
    readonly property bool readingsOn: root.japaneseOn && (Config?.options.language.japanese?.romaji ?? true) && !root.peekActive
    // What dates and times are written with (day and month names, formats):
    // Japanese while learning (日曜日, 11月), the system's otherwise.
    readonly property var locale: root.japaneseDates ? Qt.locale("ja_JP") : Qt.locale()
    // (A peek shows dates in your language too.)
    readonly property bool japaneseDates: root.japaneseOn && !root.peekActive
    property bool isScanning: scanLanguagesProcess.running
    property bool isLoading: false
    property string translationKeepSuffix: "/*keep*/"
    property string translationsDir: Quickshell.shellPath("translations")
    property string generatedTranslationsDir: Directories.shellConfig + "/translations"

    // The interface language you set (language.ui), while learning Japanese
    // too: what a peek shows (Mod+Shift+J, the bar's あ/A button).
    readonly property string baseLanguageCode: {
        var configLang = Config?.options.language.ui ?? "auto";
        if (configLang !== "auto")
            return configLang;
        return Qt.locale().name;
    }
    property string languageCode: root.japaneseOn ? "ja_JP" : root.baseLanguageCode

    // Peeking: while learning Japanese, the interface back in your language
    // for a moment (togglePeek: the bar button, Mod+Shift+J, IPC japanese
    // peek). Both are kept loaded, so it flips at once, and back.
    property bool peeking: false
    readonly property bool peekActive: root.peeking && root.japaneseOn
    onJapaneseOnChanged: if (!root.japaneseOn) root.peeking = false
    function togglePeek() {
        if (root.japaneseOn) root.peeking = !root.peeking;
    }

    // What the shell says to DAI, or in your name in a conversation with it
    // (the Japanese practice's first message, the dates in its context): in
    // your own language (language.ui) even while the interface is in
    // Japanese. Said in Japanese, it made DAI answer in nothing but
    // Japanese, too hard to learn from.
    function trSaid(text) {
        if (!text) return "";
        const key = text.toString();
        if (!root.japaneseOn) return root.tr(key);
        const b = root.baseTranslations[key];
        return b ? root.clean(b) : key;
    }
    readonly property var saidLocale: root.japaneseOn ? Qt.locale(root.baseLanguageCode) : root.locale

    // The learning aids (while learning Japanese): your language's strings
    // and each Japanese string's romaji, by English key; and the shown text
    // → its key, to say what is on screen (hint(), readingFor()).
    property var baseTranslations: ({})
    property var jaReading: ({})
    readonly property var shownToKey: {
        const out = {};
        if (!root.japaneseOn) return out;
        for (const k in root.translations) {
            const v = root.clean(root.translations[k]);
            if (v && out[v] === undefined) out[v] = k;
        }
        return out;
    }
    function clean(t) {
        t = String(t ?? "");
        return t.endsWith(root.translationKeepSuffix) ? t.substring(0, t.length - root.translationKeepSuffix.length).trim() : t;
    }
    // { en, ja, romaji, base } for a Japanese text on screen, or null (not
    // a translated string, or not learning Japanese).
    function hint(shown) {
        if (!root.japaneseOn || !shown) return null;
        const key = root.shownToKey[String(shown)];
        if (key === undefined) return null;
        return {
            en: key,
            ja: root.clean(root.translations[key] ?? ""),
            romaji: root.jaReading[key] ?? "",
            base: root.clean(root.baseTranslations[key] ?? key),
        };
    }
    // The romaji to write under a text (StyledText), "" when there is none:
    // not learning, romaji off, peeking, or nothing Japanese in it. The
    // shell's own strings from the table made at build time
    // (ja_JP@reading.json); any other Japanese (a song, a window title, a
    // date, "ワークスペース 1") from the reading helper, asked once and kept
    // (it answers later: readingRevision moves then).
    readonly property var tableReadings: {
        const out = {};
        if (!root.japaneseOn) return out;
        for (const k in root.jaReading) {
            const v = root.clean(root.translations[k] ?? "");
            if (v) out[v] = root.jaReading[k];
        }
        return out;
    }
    function hasJapanese(t) {
        return /[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]/.test(t);
    }
    function readingFor(shown) {
        if (!root.readingsOn || !shown) return "";
        let t = String(shown);
        if (!root.hasJapanese(t)) return "";
        if (t.indexOf("<") >= 0) t = t.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, "").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");
        const known = root.tableReadings[t];
        if (known !== undefined) return known;
        root.readingRevision;
        const live = root._live[t];
        if (live !== undefined) return live;
        root.askReading(t);
        return "";
    }
    // The helper's answers and what was asked, plain objects changed in place
    // (readingFor runs inside bindings: a notifying property set there would
    // loop); readingRevision is bumped once a batch of answers is in.
    property int readingRevision: 0
    property var _live: ({})
    property var _asked: ({})
    property var _queue: []
    property int _liveCount: 0
    // `nixbook-ja-reading` on PATH (installed with the setting set in Nix).
    property var readingHelper: null
    function askReading(t) {
        if (root._asked[t] || root.readingHelper === false) return;
        root._asked[t] = true;
        root._queue.push(t);
        Qt.callLater(root._sendReadings);
    }
    function _sendReadings() {
        if (!readingProc.running || !readingProc.started) return;
        while (root._queue.length > 0)
            readingProc.write(JSON.stringify(root._queue.shift()) + "\n");
    }
    Process {
        running: root.readingsOn && root.readingHelper === null
        command: ["sh", "-c", "command -v nixbook-ja-reading >/dev/null"]
        onExited: (code) => root.readingHelper = code === 0
    }
    Process {
        id: readingProc
        property bool started: false
        running: root.readingsOn && root.readingHelper === true
        command: ["nixbook-ja-reading"]
        stdinEnabled: true
        onStarted: { started = true; root._sendReadings(); }
        onRunningChanged: if (!running) {
            started = false;
            // What was asked and not answered is asked again next time.
            root._asked = ({});
            for (const t in root._live) root._asked[t] = true;
        }
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const a = JSON.parse(line);
                    if (root._liveCount > 5000) { root._live = ({}); root._liveCount = 0; }
                    root._live[a.t] = a.r ?? "";
                    root._liveCount++;
                    readingBump.restart();
                } catch (e) {}
            }
        }
    }
    // A box with a fixed height (a card, a button) that holds text: its
    // height, or what its content needs when that is more, while Japanese
    // has its romaji; just its height otherwise, so the interface is as it
    // always was. `height: Translation.roomFor(96, content.implicitHeight +
    // margins)`. A box without it gets the romaji beside its text instead.
    function roomFor(design, needed) {
        return root.readingsOn ? Math.max(design, Math.ceil(needed)) : design;
    }

    // The romaji a StyledText with a reading draws (created only for those:
    // a text without Japanese, or with the setting off, has none and looks
    // as it always did): under the text, as wide as the label, aligned,
    // wrapped or cut like it; or beside it (readingSide) where under
    // doesn't fit. Small type, the text's colour, faded.
    component ReadingLine: Text {
        readonly property Item label: parent
        text: label.reading
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: Appearance.font.family.main
        font.pixelSize: Math.max(9, Math.round(label.font.pixelSize * 0.68))
        font.hintingPreference: Font.PreferDefaultHinting
        color: label.color
        opacity: 0.65
    }
    readonly property Component readingUnder: Component {
        ReadingLine {
            // The label's whole width: its side padding is the room made for
            // this line when it is the wider one.
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3 // the room StyledText's bottomPadding leaves under it
            horizontalAlignment: label.horizontalAlignment
            wrapMode: label.wrapMode === Text.NoWrap ? Text.NoWrap : Text.Wrap
            elide: label.elide
            maximumLineCount: label.maximumLineCount
        }
    }
    readonly property Component readingBeside: Component {
        ReadingLine {
            // Right after the text, wherever it is aligned.
            readonly property real room: label.width - label.leftPadding - label.rightPadding
            readonly property real shown: Math.min(label.contentWidth, room)
            x: label.leftPadding + shown + label.readingGap
                + (label.horizontalAlignment === Text.AlignHCenter ? (room - shown) / 2
                    : label.horizontalAlignment === Text.AlignRight ? room - shown : 0)
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    // On hover, where a strip has no room for it (the bar): a pill over the
    // text with its romaji, at once (no tooltip delay), fitted to the text's
    // width so it covers nothing else, gone as the pointer leaves. Passive:
    // clicks and the widget's own hover card work as before.
    readonly property Component readingHover: Component {
        Item {
            id: hoverRoot
            readonly property Item label: parent
            anchors.fill: parent
            z: 1000
            HoverHandler { id: hoverSeen }
            Rectangle {
                id: pill
                readonly property real textWidth: Math.max(hoverRoot.label.contentWidth, 24)
                anchors.centerIn: parent
                width: pillText.width + 10
                height: Math.min(hoverRoot.label.height, pillText.implicitHeight + 4) + 2
                radius: Appearance.rounding.verysmall
                color: Appearance.colors.colTooltip
                opacity: hoverSeen.hovered ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Text {
                    id: pillText
                    anchors.centerIn: parent
                    width: pill.textWidth
                    text: hoverRoot.label.reading
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 9
                    font.family: Appearance.font.family.main
                    font.pixelSize: Math.max(9, Math.round(hoverRoot.label.font.pixelSize * 0.9))
                    color: Appearance.colors.colOnTooltip
                }
            }
        }
    }

    // Texts whose romaji was just made, checked once laid out (placeReading).
    property var _fitQueue: []
    function fitReading(item) {
        root._fitQueue.push(item);
        fitTimer.start();
    }
    Timer {
        id: fitTimer
        interval: 250
        onTriggered: {
            const items = root._fitQueue;
            root._fitQueue = [];
            for (const it of items) {
                try { it.placeReading(); } catch (e) {}
            }
        }
    }

    Timer {
        id: readingBump
        interval: 60
        onTriggered: root.readingRevision++
    }
    // What the pointer is on, for the Settings window's reading strip
    // (Config* controls call it on hover).
    property string hoveredText: ""
    readonly property var hoveredHint: root.hint(root.hoveredText)
    function hover(text, on) {
        if (!root.japaneseOn) return;
        if (on) root.hoveredText = String(text ?? "");
        else if (root.hoveredText === String(text ?? "")) root.hoveredText = "";
    }

    TranslationScanner {
        id: scanLanguagesProcess
        translationsDir: root.translationsDir
        onLanguagesScanned: (languages) => {
            root.availableLanguages = [...languages];
        }
    }

    TranslationScanner {
        id: scanGeneratedLanguagesProcess
        translationsDir: root.generatedTranslationsDir
        onLanguagesScanned: (languages) => {
            root.availableGeneratedLanguages = [...languages];
        }
    }

    onLanguageCodeChanged: {
        print("[Translation] Language changed to", root.languageCode);
        translationFileView.languageCode = root.languageCode;
        generatedTranslationFileView.languageCode = root.languageCode;
        translationFileView.reread();
        generatedTranslationFileView.reread();
    }

    TranslationReader {
        id: translationFileView
        translationsDir: root.translationsDir
        languageCode: root.languageCode
        onContentLoaded: (data) => {
            root.translations = data;
            root.isLoading = false;
        }
    }

    TranslationReader {
        id: generatedTranslationFileView
        translationsDir: root.generatedTranslationsDir
        languageCode: root.languageCode
        onContentLoaded: (data) => {
            root.generatedTranslations = data;
            root.isLoading = false;
        }
    }

    function tr(text) {
        // Special cases
        if (!text) return "";
        var key = text.toString();
        // Peeking: your own language (English: the key itself).
        if (root.peekActive) {
            const b = root.baseTranslations[key];
            return b ? root.clean(b) : key;
        }
        if (root.isLoading || (!root?.translations?.hasOwnProperty(key) && !root?.generatedTranslations?.hasOwnProperty(key)))
            return key;
        
        // Normal cases
        var translation = root.translations[key] || root.generatedTranslations[key] || key;
        // print(key, "-> [", root.translations[key], root.generatedTranslations[key], key, "] ->", translation);
        if (translation.endsWith(root.translationKeepSuffix)) {
            translation = translation.substring(0, translation.length - root.translationKeepSuffix.length).trim();
        }
        return translation;
    }

    // The learning aids' files, read only while learning Japanese.
    TranslationReader {
        id: baseFileView
        translationsDir: root.translationsDir
        languageCode: root.japaneseOn ? root.baseLanguageCode : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.baseTranslations = data
    }
    TranslationReader {
        translationsDir: root.translationsDir
        languageCode: root.japaneseOn ? "ja_JP@reading" : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.jaReading = data
    }

    component TranslationScanner: Process {
        id: translationScanner
        required property string translationsDir
        signal languagesScanned(var languages)

        command: ["find", translationScanner.translationsDir, "-name", "*.json", "-exec", "basename", "{}", ".json", ";"]
        running: true

        stdout: StdioCollector {
            id: languagesCollector
            onStreamFinished: {
                const output = languagesCollector.text;
                const files = output.trim().split('\n').map(f => f.trim());
                translationScanner.languagesScanned(files);
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                translationScanner.languagesScanned(["en_US"]);
            }
        }
    }

    component TranslationReader: FileView {
        id: translationReader
        required property string translationsDir
        property string languageCode: root.languageCode
        signal contentLoaded(var data)

        function reread() { // Proper reload in case the file was incorrect before
            translationReader.path = "";
            // No language (a learning aid while not learning): nothing read.
            if (!translationReader.languageCode) {
                translationReader.contentLoaded({});
                return;
            }
            translationReader.path = `${translationReader.translationsDir}/${translationReader.languageCode}.json`;
            translationReader.reload();
        }
        path: ""

        onLoaded: {
            var textContent = "";
            try {
                textContent = text();
                var jsonData = JSON.parse(textContent);
                translationReader.contentLoaded(jsonData);
            } catch (e) {
                console.log("[Translation] Failed to load translations:", e);
                translationReader.contentLoaded({});
            }
        }
        onLoadFailed: error => {
            translationReader.contentLoaded({});
        }
    }
}
