pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

RowLayout {
    id: root
    spacing: 6
    property alias searchInput: searchInput
    property string searchingText
    // Where the icon's centre and the typed text go, from the bar's left edge
    // (the search widget lines them up with the result rows).
    property real iconCenterX: searchIcon.implicitWidth / 2
    property real textX: searchIcon.implicitWidth + root.spacing + 10

    function forceFocus() {
        searchInput.forceActiveFocus();
    }

    // The keyboard stays in the box (like DankLauncher): these move and use
    // the result list's selection while typing.
    signal moveSelection(int delta)
    signal pageSelection(int direction)
    signal acceptSelection()
    signal completeSelection()
    // Shift+Delete: the selected result's Delete action (clipboard, layouts).
    signal deleteSelection()
    // Grid only: one tile to the side (Left/Right when nothing is typed,
    // Tab/Shift+Tab).
    signal moveItem(int delta)
    property bool gridMode: false
    // The first tile is the one selected.
    property bool onFirst: true

    enum SearchPrefixType { Action, App, Clipboard, Emojis, Symbols, Themes, Layouts, Math, ShellCommand, WebSearch, Find, DefaultSearch }

    property var searchPrefixType: {
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.action, root.searchingText)) return SearchBar.SearchPrefixType.Action;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.app, root.searchingText)) return SearchBar.SearchPrefixType.App;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.clipboard, root.searchingText)) return SearchBar.SearchPrefixType.Clipboard;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.emojis, root.searchingText)) return SearchBar.SearchPrefixType.Emojis;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.symbols, root.searchingText)) return SearchBar.SearchPrefixType.Symbols;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.themes, root.searchingText)) return SearchBar.SearchPrefixType.Themes;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.layouts, root.searchingText)) return SearchBar.SearchPrefixType.Layouts;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.math, root.searchingText)) return SearchBar.SearchPrefixType.Math;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.shellCommand, root.searchingText)) return SearchBar.SearchPrefixType.ShellCommand;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.webSearch, root.searchingText)) return SearchBar.SearchPrefixType.WebSearch;
        if (LauncherSearch.hasPrefix(Config.options.search.prefix.find, root.searchingText)) return SearchBar.SearchPrefixType.Find;
        return SearchBar.SearchPrefixType.DefaultSearch;
    }
    
    MaterialShapeWrappedMaterialSymbol {
        id: searchIcon
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: Math.max(0, root.iconCenterX - implicitWidth / 2)
        iconSize: Appearance.font.pixelSize.huge
        padding: 4 // As wide as the result rows' 36 px icon slot
        shape: switch(root.searchPrefixType) {
            case SearchBar.SearchPrefixType.Action: return MaterialShape.Shape.Pill;
            case SearchBar.SearchPrefixType.App: return MaterialShape.Shape.Clover4Leaf;
            case SearchBar.SearchPrefixType.Clipboard: return MaterialShape.Shape.Gem;
            case SearchBar.SearchPrefixType.Emojis: return MaterialShape.Shape.Sunny;
            case SearchBar.SearchPrefixType.Symbols: return MaterialShape.Shape.Clover4Leaf;
            case SearchBar.SearchPrefixType.Themes: return MaterialShape.Shape.Flower;
            case SearchBar.SearchPrefixType.Layouts: return MaterialShape.Shape.Cookie4Sided;
            case SearchBar.SearchPrefixType.Math: return MaterialShape.Shape.PuffyDiamond;
            case SearchBar.SearchPrefixType.ShellCommand: return MaterialShape.Shape.PixelCircle;
            case SearchBar.SearchPrefixType.WebSearch: return MaterialShape.Shape.SoftBurst;
            case SearchBar.SearchPrefixType.Find: return MaterialShape.Shape.Cookie4Sided;
            default: return MaterialShape.Shape.Cookie7Sided;
        }
        text: switch (root.searchPrefixType) {
            case SearchBar.SearchPrefixType.Action: return "settings_suggest";
            case SearchBar.SearchPrefixType.App: return "apps";
            case SearchBar.SearchPrefixType.Clipboard: return "content_paste_search";
            case SearchBar.SearchPrefixType.Emojis: return "add_reaction";
            case SearchBar.SearchPrefixType.Symbols: return "interests";
            case SearchBar.SearchPrefixType.Themes: return "palette";
            case SearchBar.SearchPrefixType.Layouts: return "view_quilt";
            case SearchBar.SearchPrefixType.Math: return "calculate";
            case SearchBar.SearchPrefixType.ShellCommand: return "terminal";
            case SearchBar.SearchPrefixType.WebSearch: return "travel_explore";
            case SearchBar.SearchPrefixType.Find: return "manage_search";
            case SearchBar.SearchPrefixType.DefaultSearch: return "search";
            default: return "search";
        }
    }
    ToolbarTextField { // Search box
        id: searchInput
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        implicitHeight: 40
        leftPadding: Math.max(4, root.textX - x)
        focus: GlobalStates.overviewOpen
        font.pixelSize: Appearance.font.pixelSize.normal
        placeholderText: Translation.tr("Search, calculate or run")
        // Fills the launcher's fixed width: no resize while typing.
        Layout.fillWidth: true

        onTextChanged: LauncherSearch.query = text

        onAccepted: root.acceptSelection()

        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier;
            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                root.moveSelection(1);
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                root.moveSelection(-1);
            } else if (event.key === Qt.Key_PageDown) {
                root.pageSelection(1);
            } else if (event.key === Qt.Key_PageUp) {
                root.pageSelection(-1);
            // Left/Right go from tile to tile: with nothing typed, or once
            // the cursor is at the end of what is (Left there only when there
            // is a tile before: on the first one it goes back in the text).
            } else if (root.gridMode && !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) && searchInput.selectedText === ""
                    && (event.key === Qt.Key_Right && searchInput.cursorPosition === searchInput.length
                        || event.key === Qt.Key_Left && searchInput.cursorPosition === searchInput.length && (searchInput.length === 0 || !root.onFirst))) {
                root.moveItem(event.key === Qt.Key_Right ? 1 : -1);
            } else if (root.gridMode && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                root.moveItem(event.key === Qt.Key_Tab ? 1 : -1);
            } else if (event.key === Qt.Key_Tab) {
                root.completeSelection();
            } else if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier)) {
                root.deleteSelection();
            } else {
                return;
            }
            event.accepted = true;
        }
    }

    IconToolbarButton {
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        Layout.rightMargin: 4
        onClicked: {
            GlobalStates.overviewOpen = false;
            Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "search"]);
        }
        text: "image_search"
        StyledToolTip {
            text: Translation.tr("Google Lens")
        }
    }
}
