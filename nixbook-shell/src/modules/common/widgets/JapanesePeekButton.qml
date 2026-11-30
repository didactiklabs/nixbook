import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

// Learning Japanese: flips the interface back to your language and back
// (Translation.togglePeek; also Mod+Shift+J and IPC `japanese peek`); right
// click starts a practice conversation with DAI. Shows
// あ while in Japanese, your language's code while peeking. Only while the
// interface is in Japanese (language.japanese.enable).
RippleButton {
    id: root
    // The bar's: a compact square.
    property bool compact: false
    readonly property string baseCode: {
        const lang = Translation.baseLanguageCode.split(/[_.@-]/)[0];
        return (lang && lang !== "C" && lang !== "POSIX" ? lang : "en").toUpperCase();
    }
    visible: Translation.japaneseOn
    implicitHeight: root.compact ? 26 : 34
    implicitWidth: root.compact ? 30 : (peekRow.implicitWidth + 20)
    buttonRadius: Appearance.rounding.full
    toggled: Translation.peekActive
    colBackground: root.compact ? "transparent" : Appearance.colors.colLayer2
    colBackgroundHover: root.compact ? Appearance.colors.colLayer1Hover : Appearance.colors.colLayer2Hover
    releaseAction: () => Translation.togglePeek()
    // Right click: practise Japanese with DAI (Ai.startJapanesePractice).
    altAction: () => Ai.startJapanesePractice()

    contentItem: RowLayout {
        id: peekRow
        anchors.centerIn: parent
        spacing: 6
        StyledText {
            Layout.alignment: Qt.AlignVCenter
            text: Translation.peekActive ? root.baseCode : "あ"
            font.pixelSize: root.compact ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.large
            font.weight: Font.DemiBold
            color: root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
        StyledText {
            visible: !root.compact
            Layout.alignment: Qt.AlignVCenter
            // Says what a click does, in the language shown after it.
            text: Translation.peekActive ? "日本語に戻る" : Translation.tr("Show in my language")
            font.pixelSize: Appearance.font.pixelSize.small
            color: root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
    }

    // The bar's has a hover card below the bar instead (bar/JapanesePeek.qml):
    // a tooltip there covered the icons beside it and took their clicks.
    StyledToolTip {
        extraVisibleCondition: !root.compact
        text: (Translation.peekActive ? "日本語に戻る (Mod+Shift+J)" : Translation.tr("Show the interface in my language (Mod+Shift+J)"))
            + "\n" + Translation.tr("Right click: practise Japanese with DAI")
    }
}
