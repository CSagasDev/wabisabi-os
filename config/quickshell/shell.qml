// Wabi · the desktop in Quickshell. Style: separate bubbles, the "smile" on mouse over and the
// matugen colors. Everything happens inside each panel.
//   Bar.qml                one bar per monitor; its panels are built on open (LazyLoader) and freed on close
//   NotificationPopups.qml notifications that show up at the top right
//   Indicator.qml          volume and brightness when they change (replaces swayosd)
//   Calculator.qml         the calculator (IPC "calculator"); its window panels/PanelCalculator.qml exists only while it is open
//   components/            visual pieces (Bubble, Smile, ListRow, Button…)  ·  panels/  one file per panel
//   services/              shared data (Theme, Audio, Bt, Notifications…), one per topic; I18n = the user-visible texts
//   i18n/ (project root)   texts per language: es.json (base) and en.json
// Started with scripts/wabi-desktop (or "wabi-desktop test" inside Omarchy: the wifi, Bluetooth and
// power clicks only announce and the notifications are samples). Volume and music are real in the test too.
import Quickshell
import qs.services

ShellRoot {
    ThemeSource {}                                     // the shared theme (module Wabi): read first
    Variants {
        // test: WABI_NO_BAR=1 no bars · WABI_ONLY_SCREEN=eDP-1 bars on that monitor only
        model: System.noBar ? [] : (System.onlyScreen ? Quickshell.screens.filter(s => s.name === System.onlyScreen) : Quickshell.screens)
        Bar {}
    }
    NotificationPopups {}
    Indicator {}
    Calculator {}
    Launcher { id: launcher }                                        // the menu and the app launcher (open on demand)
    Lock {}                                            // lock screen (its preview, for now)
    Hub { id: hub }                                             // Settings window (opens on demand)
    Power {}                                           // the power screen (opens on demand)
    Capture {}                                         // the capture bar (opens on demand)
    Welcome { launcher: launcher; hub: hub }                                         // the welcome (opens on demand)
    Polkit {}                                          // the password window for administrator things
}
