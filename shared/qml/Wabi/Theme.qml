pragma Singleton
import QtQuick

// Wabi · the shared theme: everything visual (colors, measures, letters, times, opacity and blur per element, the
// layout of the bar). Pure Qt Quick, so the desktop (Quickshell) AND the apps (wabifiles…) use the same one with
// "import Wabi". It does not read files itself: whoever hosts it reads them, watches them and calls applyTexts():
//   theme/defaults.json (factory) → colors.scss (matugen, from the wallpaper) → theme.json of the user (wins).
// The fallbacks after "??" are the factory values, only so nothing is empty before the first applyTexts().
QtObject {
    id: theme

    // ---- the merged data (factory ← colors ← user) ----
    property var d: ({})
    readonly property var m: d.measures || ({})
    readonly property var t: d.times || ({})
    readonly property var s: d.shades || ({})

    // defaults = text of defaults.json · colors = text of colors.scss · user = text of the user's theme.json ("" if none)
    // styles / palettes = texts of theme/styles.json and theme/palettes.json ("" if the host does not have them).
    // Order: factory ← the chosen STYLE (form) ← the wallpaper's colors ← the chosen PALETTE (if not "wallpaper") ← the user.
    function applyTexts(defaults, colors, user, styles, palettes) {
        let base = {}, mine = {}, allStyles = {}, allPalettes = {};
        try { base = JSON.parse(defaults || "{}") } catch (e) { console.warn("Wabi theme: defaults.json is not valid JSON") }
        try { mine = JSON.parse(user || "{}") } catch (e) { console.warn("Wabi theme: theme.json is not valid JSON, ignored") }
        try { allStyles = JSON.parse(styles || "{}") } catch (e) { console.warn("Wabi theme: styles.json is not valid JSON") }
        try { allPalettes = JSON.parse(palettes || "{}") } catch (e) { console.warn("Wabi theme: palettes.json is not valid JSON") }
        const fromWallpaper = {}, re = /\$([a-z_]+):\s*(#[0-9a-fA-F]{6})/g;
        let x; while ((x = re.exec(colors || "")) !== null) fromWallpaper[x[1]] = x[2];
        const styleName = allStyles[mine.style] ? mine.style : (base.style || "cristal");     // one that is not there: the base
        const paletteName = allPalettes[mine.palette] ? mine.palette : "wallpaper";
        let out = merge(base, allStyles[styleName] || {});
        out = merge(out, { colors: fromWallpaper });
        if (paletteName !== "wallpaper") out = merge(out, allPalettes[paletteName]);
        out = merge(out, mine);
        out.style = styleName; out.palette = paletteName;
        out.wallpaperColors = fromWallpaper;            // for the Hub's gallery ("from the wallpaper")
        out.styleNames = Object.keys(allStyles).filter(k => !k.startsWith("_"));
        out.paletteList = allPalettes;                   // name → { colors }
        d = out;
    }
    function merge(a, b) {          // deep merge of plain objects: b wins
        const out = Object.assign({}, a);
        for (const k in b) {
            const v = b[k];
            out[k] = (v && typeof v === "object" && !Array.isArray(v) && a[k] && typeof a[k] === "object") ? merge(a[k], v) : v;
        }
        return out;
    }

    // ---- letters ----
    readonly property string fontFamily: (d.font && d.font.family) || "AdwaitaMono Nerd Font"
    readonly property string iconFont: (d.font && d.font.icon) || "AdwaitaMono Nerd Font Propo"

    // ---- colors (from the wallpaper) ----
    readonly property var cBase: Object.assign({"primary": "#85d6c1", "on_primary": "#00382e", "secondary": "#b1ccc4", "tertiary": "#a8cae0", "surface": "#0e1513", "container": "#1b211f", "container_high": "#252b29", "text": "#dee4e0", "text_dim": "#bfc9c4", "outline": "#89938f", "error": "#ffb4ab"}, d.colors || {})
    // the wallpaper's hue in the backgrounds: matugen's surface is almost black (5 % light); a bit of the primary in the
    // surfaces (shades.tint, 0 = none) lets the wallpaper's color show. Cards, buttons and rows are layers drawn over it,
    // so the difference between them stays. Only with the wallpaper's colors: a fixed palette keeps its own surfaces.
    readonly property real tint: s.tint ?? 0.08
    readonly property var c: {
        const o = Object.assign({}, cBase);
        if (paletteName === "wallpaper" && tint > 0)
            for (const k of ["surface", "container", "container_high"])
                if (o[k]) o[k] = String(Qt.tint(o[k], Qt.alpha(o.primary, tint)));
        return o;
    }

    // shades of the panel pieces: the text and the primary with transparency, so they always stand apart from whatever
    // is under them, with a dark or a light theme. fill 0.14 ≈ contrast 1.4 against the panel background; line 0.5 ≈ 3.6
    // (measured over the background; with 0.35 it gave 2.4).
    readonly property color fill: Qt.alpha(c.text, s.fill ?? 0.14)                       // what is touched: buttons, rows, fields
    readonly property color fillHover: Qt.alpha(c.text, s.fillHover ?? 0.2)
    readonly property color fillSelected: Qt.alpha(c.primary, s.fillSelected ?? 0.16)        // chosen or connected row
    readonly property color fillSelectedHover: Qt.alpha(c.primary, s.fillSelectedHover ?? 0.26)
    readonly property color fillCard: Qt.alpha(c.text, s.fillCard ?? 0.08)               // cards: they carry buttons on top
    readonly property color line: Qt.alpha(c.primary, s.line ?? 0.5)                    // thin border of what is touched
    readonly property color lineSelected: Qt.alpha(c.primary, s.lineSelected ?? 0.85)
    readonly property color lineCard: Qt.alpha(c.primary, s.lineCard ?? 0.22)
    readonly property color track: Qt.alpha(c.text, s.track ?? 0.14)                    // background of level bars and sliders
    readonly property real alphaDisabled: s.alphaDisabled ?? 0.65               // text of what cannot be used (contrast 5.0)
    // the active thing (filled with the primary) also answers the mouse: a lighter fill, and the smile in the dark text color
    readonly property color fillActiveHover: Qt.tint(c.primary, Qt.alpha(c.text, s.activeHover ?? 0.28))

    // FIXED alerts, never from the wallpaper (with some wallpapers matugen gives an "error" equal to the primary): every
    // error, danger or alert uses these. red #FF3B30: ΔE ≥ 24.5 from every matugen primary · amber #FF9100: ΔE ≥ 12.3,
    // and 26.6 from the red. What is critical also carries a shape (thicker border, ring, crossed-out icon), not just color.
    readonly property color amber: (d.fixed && d.fixed.amber) || "#FF9100"
    readonly property color fixedRed: (d.fixed && d.fixed.red) || "#FF3B30"
    readonly property color fillDanger: Qt.alpha(fixedRed, s.fillDanger ?? 0.14)       // red tint, so the red text keeps contrast 4.5
    readonly property color fillDangerHover: Qt.alpha(fixedRed, s.fillDangerHover ?? 0.22)
    readonly property color lineDanger: Qt.alpha(fixedRed, s.lineDanger ?? 0.75)       // contrast 3.4 against the panel

    // ---- measures (px). Radii: the smile follows them, so a piece and its smile always take the same one ----
    readonly property int radiusControl: m.radiusControl ?? 8   // buttons, list rows, fields, menu entries
    readonly property int radiusCard: m.radiusCard ?? 10   // cards and data boxes
    readonly property int radiusPanel: m.radiusPanel ?? 12   // panels and popups
    readonly property int borderWidth: m.borderWidth ?? 1
    readonly property int ringWidth: m.ringWidth ?? 2   // ring of a bubble (other monitor, Claude level)
    readonly property int smileThickness: m.smileThickness ?? 2   // letters (px)
    readonly property int fontNote: m.fontNote ?? 10   // small detail text
    readonly property int fontText: m.fontText ?? 12   // normal text
    readonly property int fontSub: m.fontSub ?? 14   // calendar month, now-playing title, tray icons
    readonly property int fontTitle: m.fontTitle ?? 16   // titles of the panels
    readonly property int fontBig: m.fontBig ?? 18   // date of the calendar, battery %, current account of the calculator
    readonly property int fontKey: m.fontKey ?? 16   // keys of the calculator
    readonly property int fontKeySymbol: m.fontKeySymbol ?? 20   // ÷ × − + = and the backspace icon on the keys (small in the font at 16)
    readonly property int fontDisplay: m.fontDisplay ?? 24   // result of the calculator
    readonly property int iconSize: m.iconSize ?? 14   // icon of a bubble in the bar, tray image, menu mark
    readonly property int iconSizeBig: m.iconSizeBig ?? 16   // icon of a button, of a music control, mark of a menu entry
    readonly property int iconSizeRow: m.iconSizeRow ?? 18   // icon of a list row
    readonly property int barHeight: m.barHeight ?? 30
    readonly property int bubble: m.bubble ?? 24   // bubble diameter in the bar and in the panels
    readonly property int bubbleBig: m.bubbleBig ?? 32   // music controls and the Claude/notification icon of a card
    readonly property int controlHeight: m.controlHeight ?? 30   // button, password field, menu entry
    readonly property int controlHeightSmall: m.controlHeightSmall ?? 24   // small button (wifi band)
    readonly property int controlHeightIcon: m.controlHeightIcon ?? 52   // button with the icon on top
    readonly property int controlMargin: m.controlMargin ?? 12   // on each side of a button's text
    readonly property int controlMarginSmall: m.controlMarginSmall ?? 8
    readonly property int rowHeight: m.rowHeight ?? 46   // list row
    readonly property int separatorHeight: m.separatorHeight ?? 10   // separator of a menu
    readonly property int tooltipHeight: m.tooltipHeight ?? 28
    readonly property int iconBox: m.iconBox ?? 24   // box of the icon of a row
    readonly property int panelWidth: m.panelWidth ?? 340
    readonly property int panelWidthWide: m.panelWidthWide ?? 380   // calendar
    readonly property int panelPadding: m.panelPadding ?? 14
    readonly property int panelSpacing: m.panelSpacing ?? 8
    readonly property int panelMaxHeight: m.panelMaxHeight ?? 560
    readonly property int panelGap: m.panelGap ?? 4   // between the bar and its panel
    readonly property int screenMargin: m.screenMargin ?? 8   // a panel never gets closer than this to the edge of the screen
    readonly property int cardWidth: m.cardWidth ?? 312
    readonly property int cardPadding: m.cardPadding ?? 12
    readonly property int gapTiny: m.gapTiny ?? 2   // spaces: tiny 2 · small 4 · normal 6 · medium 8 · large 10
    readonly property int gapSmall: m.gapSmall ?? 4
    readonly property int gap: m.gap ?? 6   // normal space between bubbles and buttons
    readonly property int gapMedium: m.gapMedium ?? 8
    readonly property int gapLarge: m.gapLarge ?? 10
    readonly property int dotSize: m.dotSize ?? 2   // "has windows" dot of a workspace bubble
    readonly property int dotBottom: m.dotBottom ?? 6   // its distance to the bottom edge of the bubble
    readonly property int statusDot: m.statusDot ?? 6   // unread dot of a card, working dot of a Claude session
    readonly property int labelWidth: m.labelWidth ?? 72   // name column of a data box
    readonly property int barThickness: m.barThickness ?? 6   // level bar
    readonly property int knob: m.knob ?? 14   // knob of a slider
    readonly property int valueWidth: m.valueWidth ?? 40   // percentage next to a slider
    readonly property int appNameWidth: m.appNameWidth ?? 100   // app name in the volume per app
    readonly property int playerNameMax: m.playerNameMax ?? 160   // app name next to "Now playing"
    readonly property int calendarCell: m.calendarCell ?? 30   // a day of the calendar
    readonly property int calendarGap: m.calendarGap ?? 14   // between the days of a week
    readonly property int keyWidth: m.keyWidth ?? 72   // key of the calculator (4 per row: 4 keys + 3 gaps + 2 paddings = 334)
    readonly property int keyHeight: m.keyHeight ?? 40
    readonly property int calcHistoryHeight: m.calcHistoryHeight ?? 16   // one of the two old accounts of the calculator
    readonly property int calcAccountHeight: m.calcAccountHeight ?? 28   // the current account
    readonly property int calcResultHeight: m.calcResultHeight ?? 32   // its result (or the message that takes its place)
    readonly property int indicatorWidth: m.indicatorWidth ?? 240   // volume / brightness pill
    readonly property int indicatorHeight: m.indicatorHeight ?? 40
    readonly property int indicatorBar: m.indicatorBar ?? 136
    readonly property int indicatorPad: m.indicatorPad ?? 16
    readonly property int indicatorBottom: m.indicatorBottom ?? 64   // its distance to the bottom edge of the screen
    readonly property int barMargin: m.barMargin ?? 2
    readonly property int barNudge: m.barNudge ?? 1   // vertical offset of the bar bubbles (optical centering)

    // islands of the bar: each group (workspaces, music, clock, status) in one translucent pill with a 1 px border
    readonly property int islandHeight: m.islandHeight ?? 30
    readonly property int islandPadding: m.islandPadding ?? 10   // inside, on each side
    readonly property int islandSpacing: m.islandSpacing ?? 8    // between the pieces of an island
    readonly property int islandRadius: m.islandRadius ?? 12
    readonly property int islandEdge: m.islandEdge ?? 6          // from the first and last island to the edge of the screen
    readonly property color lineIsland: Qt.alpha(s.lineOn === "primary" ? c.primary : c.text, s.lineIsland ?? 0.14)   // wireframe: primary lines
    readonly property real round: (d.shape && d.shape.round) ?? 1    // how round the round things are: 1 circles · 0 squares (pixel)
    readonly property string styleName: d.style || "cristal"
    readonly property string paletteName: d.palette || "wallpaper"
    readonly property string colorStrength: d.colorStrength === "soft" ? "soft" : "vivid"      // of the colors from the wallpaper
    // workspace marks (without numbers): pill = here · ring = seen on another monitor · dot = has windows · dim dot = empty
    readonly property int wsDot: m.wsDot ?? 6
    readonly property int wsPillWidth: m.wsPillWidth ?? 20
    readonly property int wsPillHeight: m.wsPillHeight ?? 10
    readonly property int wsRingSize: m.wsRingSize ?? 10
    readonly property int wsMarkBox: m.wsMarkBox ?? 12      // box of a dot or ring (the pill takes wsPillWidth)
    readonly property int wsSpacing: m.wsSpacing ?? 4       // between the marks (the click also covers this gap)
    readonly property int mediaMaxWidth: m.mediaMaxWidth ?? 220  // song in the bar
    readonly property int mediaMinWidth: m.mediaMinWidth ?? 40   // less room than this: only the icon and the button
    readonly property bool wsNumbers: (d.bar && d.bar.workspaceNumbers) ?? false   // the bubbles with numbers, as before

    // the Hub (Settings window)
    readonly property int hubWidth: m.hubWidth ?? 920
    readonly property int hubHeight: m.hubHeight ?? 620
    readonly property int hubSidebarWidth: m.hubSidebarWidth ?? 224
    readonly property int hubPagePadding: m.hubPagePadding ?? 24
    readonly property int settingRowHeight: m.settingRowHeight ?? 44
    readonly property int sliderWidth: m.sliderWidth ?? 220
    readonly property int swatch: m.swatch ?? 20            // a color sample
    readonly property int searchHeight: m.searchHeight ?? 34
    readonly property int blurColumn: m.blurColumn ?? 80     // the "blur" column of the transparency card

    // the wallpaper picker (carousel): the chosen card at full size, the others smaller and dimmer
    readonly property int wallCardWidth: m.wallCardWidth ?? 320
    readonly property int wallCardHeight: m.wallCardHeight ?? 180
    readonly property int wallSpacing: m.wallSpacing ?? 16
    readonly property int wallPickerWidth: m.wallPickerWidth ?? 1120
    readonly property real wallSideScale: (d.wallpapers && d.wallpapers.sideScale) ?? 0.86
    readonly property real wallSideOpacity: (d.wallpapers && d.wallpapers.sideOpacity) ?? 0.55

    // the lock screen
    readonly property int lockTimeSize: m.lockTimeSize ?? 96        // the clock of the "serene" style
    readonly property int lockPosterSize: m.lockPosterSize ?? 168   // the hour and minutes of the "poster" style
    readonly property int lockFieldWidth: m.lockFieldWidth ?? 320
    readonly property int lockCardWidth: m.lockCardWidth ?? 380
    readonly property int lockCover: m.lockCover ?? 56               // the album cover of the music card
    readonly property int lockMargin: m.lockMargin ?? 32             // from the edges of the screen
    readonly property int lockThumbWidth: m.lockThumbWidth ?? 288     // a style in the Hub's gallery (16:9)
    readonly property int lockThumbHeight: m.lockThumbHeight ?? 162

    // the menu and the app launcher (one window): its width, how many rows show, and how far down it opens
    readonly property int launcherWidth: m.launcherWidth ?? 460
    readonly property int launcherRows: m.launcherRows ?? 8
    readonly property real launcherTopRatio: (d.launcher && d.launcher.topRatio) ?? 0.16
    readonly property int launcherRowHeight: m.launcherRowHeight ?? 48
    readonly property int launcherTile: m.launcherTile ?? 32       // the tinted square of a row's icon
    readonly property int sealSize: m.sealSize ?? 40               // Wabi's seal (侘), like a Japanese hanko
    readonly property int keycapHeight: m.keycapHeight ?? 20
    // the seal's letter: Noto Serif CJK JP Bold cut down to 侘 and 寂 (fonts/WabiSeal.otf, 4 KB, OFL), loaded here so the
    // seal reads everywhere without the ~300 MB of Japanese fonts (a clean Arch does not have them)
    property FontLoader sealLoader: FontLoader { source: Qt.resolvedUrl("fonts/WabiSeal.otf") }
    readonly property string sealFont: (d.font && d.font.seal) || (sealLoader.status === FontLoader.Ready ? sealLoader.name : "Noto Serif CJK JP")
    readonly property string promptSymbol: (d.prompt && d.prompt.symbol) || "❯"   // the prompt of every search (and the terminal's)

    // ---- times (ms) and motion ----
    readonly property int timeSwitch: t.timeSwitch ?? 120   // the knob of a switch moving
    readonly property int timeFade: t.timeFade ?? 200   // a popup leaving
    readonly property int timeTooltipDelay: t.timeTooltipDelay ?? 600   // mouse still over the Claude logo before its tooltip
    readonly property int timeIndicator: t.timeIndicator ?? 1500   // volume / brightness indicator on screen
    readonly property int timePopup: t.timePopup ?? 5000   // notification popup on screen
    readonly property int easing: Easing[(d.motion && d.motion.easing) || "OutCubic"] ?? Easing.OutCubic

    // ---- opacity and blur, per element: "bar", "panels", "notifications", "widgets" ----
    // (the general control of Settings writes the four; scripts/wabi-theme set surfaces.opacity does the same)
    function surface(el) { return (d.surfaces && d.surfaces[el]) || ({}) }
    function surfaceAlpha(el) { return surface(el).opacity ?? 0.95 }
    function surfaceBlur(el) { return surface(el).blur ?? true }
    readonly property int blurSize: (d.surfaces && d.surfaces.blurSize) ?? 9   // global in Hyprland

    // ---- the windows (apps): the active one and the others; Hyprland draws it (config/hypr/hyprland.lua reads these) ----
    readonly property real windowActive: (d.windows && d.windows.active) ?? 1.0
    readonly property real windowInactive: (d.windows && d.windows.inactive) ?? 0.94

    // ---- layout of the bar ----
    readonly property string barPosition: (d.bar && d.bar.position) || "top"      // "top" | "bottom"
    readonly property bool barAtBottom: barPosition === "bottom"
    readonly property bool barFloating: (d.bar && d.bar.floating) ?? false        // away from the edge of the screen
    readonly property bool agentLogo: ((d.bar && d.bar.agentIcon) || "generic") === "brand"   // the agent's icon: "generic" | "brand"
    readonly property int barFloatGap: barFloating ? ((d.bar && d.bar.floatGap) ?? 6) : 0
}
