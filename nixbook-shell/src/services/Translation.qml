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
    // The Japanese learning levels' files (ja_JP@romaji…) aren't languages of
    // their own: they are chosen by language.japanese.level.
    property var allAvailableLanguages: {
        const combined = new Set([...root.availableLanguages, ...root.availableGeneratedLanguages]);
        return Array.from(combined).filter(l => l.indexOf("@") < 0).sort();
    }
    // language.japanese.level → the file read: 1 romaji, 2 kana, 3 furigana,
    // 4 Japanese (ja_JP.json). Each was made within the English's width
    // (scripts/ja-ui-text.py), so menus keep their size.
    readonly property var japaneseLevels: ["", "ja_JP@romaji", "ja_JP@kana", "ja_JP@furigana", "ja_JP"]
    readonly property int japaneseLevel: Math.max(0, Math.min(4, Config?.options.language.japanese?.level ?? 0))
    // What dates and times are written with (day and month names, formats):
    // Japanese from the kanji level up (日曜日, 11月), the system's otherwise
    // (romaji and kana have no Japanese date to read: 日 is a kanji).
    readonly property var locale: root.japaneseDates ? Qt.locale("ja_JP") : Qt.locale()
    // (A peek shows dates in your language too.)
    readonly property bool japaneseDates: root.japaneseLevel >= 3 && !root.peekActive
    property bool isScanning: scanLanguagesProcess.running
    property bool isLoading: false
    property string translationKeepSuffix: "/*keep*/"
    property string translationsDir: Quickshell.shellPath("translations")
    property string generatedTranslationsDir: Directories.shellConfig + "/translations"

    // The interface language you set (language.ui), whatever the Japanese
    // level: what a peek shows (Mod+Shift+J, the bar's あ/A button).
    readonly property string baseLanguageCode: {
        var configLang = Config?.options.language.ui ?? "auto";
        if (configLang !== "auto")
            return configLang;
        return Qt.locale().name;
    }
    property string languageCode: root.japaneseLevel > 0 ? root.japaneseLevels[root.japaneseLevel] : root.baseLanguageCode

    // Peeking: while learning Japanese, the interface back in your language
    // for a moment (togglePeek: the bar button, Mod+Shift+J, IPC japanese
    // peek). Both are kept loaded, so it flips at once, and back.
    property bool peeking: false
    readonly property bool peekActive: root.peeking && root.japaneseLevel > 0
    onJapaneseLevelChanged: if (root.japaneseLevel === 0) root.peeking = false
    function togglePeek() {
        if (root.japaneseLevel > 0) root.peeking = !root.peeking;
    }

    // The learning aids (japaneseLevel > 0): your language's strings, the
    // Japanese as written, in kana and in romaji, by English key; and the
    // shown text → its key, to explain what is on screen (hint()).
    property var baseTranslations: ({})
    property var jaPlain: ({})
    property var jaKana: ({})
    property var jaRomaji: ({})
    readonly property var shownToKey: {
        const out = {};
        if (root.japaneseLevel === 0) return out;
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
    // { en, ja, kana, romaji, base } for a text shown at the current level,
    // or null (not a translated string, or not learning Japanese).
    function hint(shown) {
        if (root.japaneseLevel === 0 || !shown) return null;
        const key = root.shownToKey[String(shown)];
        if (key === undefined) return null;
        return {
            en: key,
            ja: root.clean(root.jaPlain[key] ?? ""),
            kana: root.clean(root.jaKana[key] ?? ""),
            romaji: root.clean(root.jaRomaji[key] ?? ""),
            base: root.clean(root.baseTranslations[key] ?? key),
        };
    }
    // What the pointer is on, for the Settings window's reading strip
    // (Config* controls call it on hover).
    property string hoveredText: ""
    readonly property var hoveredHint: root.hint(root.hoveredText)
    function hover(text, on) {
        if (root.japaneseLevel === 0) return;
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
        languageCode: root.japaneseLevel > 0 ? root.baseLanguageCode : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.baseTranslations = data
    }
    TranslationReader {
        translationsDir: root.translationsDir
        languageCode: root.japaneseLevel > 0 ? "ja_JP" : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.jaPlain = data
    }
    TranslationReader {
        translationsDir: root.translationsDir
        languageCode: root.japaneseLevel > 0 ? "ja_JP@kana" : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.jaKana = data
    }
    TranslationReader {
        translationsDir: root.translationsDir
        languageCode: root.japaneseLevel > 0 ? "ja_JP@romaji" : ""
        printErrors: false
        onLanguageCodeChanged: reread()
        Component.onCompleted: reread()
        onContentLoaded: (data) => root.jaRomaji = data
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
