import QtQuick
import Quickshell

import qs.modules.common
import qs.services
import qs.modules.ii.background
import qs.modules.ii.bar
import qs.modules.ii.dock
import qs.modules.ii.equalizer
import qs.modules.ii.kiroshi
import qs.modules.ii.layoutRestore
import qs.modules.ii.lock
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenDisplay
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.overview
import qs.modules.ii.partyReactions
import qs.modules.ii.polkit
import qs.modules.ii.settings
import qs.modules.ii.anki
import qs.modules.ii.regionSelector
import qs.modules.ii.screenCorners
import qs.modules.ii.screenTranslator
import qs.modules.ii.sessionScreen
import qs.modules.ii.sidebarHandles
import qs.modules.ii.sidebarLeft
import qs.modules.ii.sidebarRight
import qs.modules.ii.smartClipboard
import qs.modules.ii.splash
import qs.modules.ii.tasks
import qs.modules.ii.notesApp
import qs.modules.ii.contactsApp
import qs.modules.ii.accounts
import qs.modules.ii.calendarApp
import qs.modules.ii.overlay
import qs.modules.ii.undo
import qs.modules.ii.verticalBar
import qs.modules.ii.wallpaperSelector
import qs.modules.ii.desktopMenu
import qs.modules.ii.dropover
import qs.modules.ii.frame

Scope {
    PanelLoader { extraCondition: !Config.options.bar.vertical; component: Bar {} }
    PanelLoader { component: Background {} }
PanelLoader { component: AnkiIpc {} }
    PanelLoader { component: WidgetsPeek {} }
    PanelLoader { extraCondition: Config.options.dock.enable; component: Dock {} }
    PanelLoader { component: EqualizerPopup {} }
    PanelLoader { component: Lock {} }
    PanelLoader { extraCondition: Config.options.lock.unlockFade; component: UnlockFade {} }
    PanelLoader { component: MediaControls {} }
    PanelLoader { component: NotificationPopup {} }
    PanelLoader { component: OnScreenDisplay {} }
    PanelLoader { component: OnScreenKeyboard {} }
    PanelLoader { component: Overlay {} }
    PanelLoader { component: Overview {} }
    PanelLoader { extraCondition: Party.enabled; component: PartyReactions {} }
    PanelLoader { component: Polkit {} }
    PanelLoader { component: RegionSelector {} }
    PanelLoader { component: ScreenCorners {} }
    PanelLoader { component: ScreenTranslator {} }
    PanelLoader { component: SessionScreen {} }
    PanelLoader { component: SidebarHandles {} }
    PanelLoader { component: SidebarLeft {} }
    PanelLoader { component: SidebarRight {} }
    PanelLoader { extraCondition: Config.options.bar.vertical; component: VerticalBar {} }
    PanelLoader { component: WallpaperSelector {} }
    PanelLoader { component: TasksApp {} }
    PanelLoader { component: NotesApp {} }
    PanelLoader { component: ContactsApp {} }
    PanelLoader { component: AccountsWindow {} }
    PanelLoader { component: CalendarApp {} }
    PanelLoader { component: Settings {} }
    PanelLoader { component: DesktopMenu {} }
    PanelLoader { component: DropShelfPanel {} }
    PanelLoader { component: NiriBackdrop {} }
    PanelLoader { component: ScreenFrame {} }
    PanelLoader { component: LayoutRestoreOverlay {} }
    PanelLoader { component: KiroshiScan {} }
    PanelLoader { component: SmartClipboardChips {} }
    PanelLoader { component: UndoToast {} }
    // Loading screen while the Preloader builds every popup (last, so it is
    // stacked above the other overlay surfaces mapped during boot).
    PanelLoader { component: BootSplash {} }
}
