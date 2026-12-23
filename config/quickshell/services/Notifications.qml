pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// Notifications: the panel list, the popups (the last 3, they go away after 5 s) and Do Not Disturb.
// Critical ones show even with Do Not Disturb. With the notifications panel open no popups show: the notification
// goes straight into the list being looked at.
// In Wabi the desktop IS the system notification receiver (NotificationServer).
// In the test inside Omarchy (WABI_TEST=1) that place already belongs to Omarchy's Quickshell: it is not registered and
// sample notifications are used over IPC →  qs -p config/quickshell/shell.qml ipc call notifications add APP TITLE TEXT
Singleton {
    id: notifications
    property bool dnd: false
    // each notification: { id, app, title, body, icon, actions: [{ id, text }], isDefault, transient, critical,
    //                      time, read, n }
    // (n = the real system notification, for its actions and to close it; null in the samples)
    property var list: []
    property var popups: []              // ids of the ones shown at the top right
    property int nextId: 1
    readonly property int unread: list.filter(a => !a.read).length
    readonly property int limit: 50      // the oldest are dropped: each real notification kept takes memory
    // open notification panels (one per bar at most); opened and closed by PanelNotifications
    property int openPanels: 0
    onOpenPanelsChanged: if (openPanels > 0) popups = []   // they are already in the list being seen

    // does it show as a popup? Not with the panel open; with Do Not Disturb, only the critical ones
    function showsPopup(a) { return openPanels === 0 && (!dnd || a.critical) }

    function find(id) { return list.find(a => a.id === id) }

    // ---------- incoming ----------
    function add(app, title, body) {      // the samples (IPC); critical = title that starts with "!"
        put({ app: app, title: title, body: body, icon: "", actions: [], isDefault: false, transient: false,
              critical: title.startsWith("!"), n: null });
    }
    function put(data) {
        const a = Object.assign({ id: nextId++, time: Date.now(), read: false }, data);
        const fresh = [a].concat(list);
        list = fresh.slice(0, limit);
        fresh.slice(limit).forEach(v => { if (v.n) v.n.dismiss() });
        if (showsPopup(a)) popups = [a.id].concat(popups).slice(0, 3);
        return a.id;
    }
    function fromSystem(n) {
        n.tracked = true;                // if not, Quickshell deletes it when this function ends
        // the list is changed later: changing it while a Repeater builds its cards can bring Quickshell down
        Qt.callLater(() => {
            if (!n) return;
            const id = notifications.put(notifications.dataOf(n));
            n.closed.connect(() => notifications.drop(id));      // the app withdrew it, or we closed it here
            // a notification the app replaces (replaces_id) changes its data without arriving again
            const renewThis = () => notifications.renew(id);
            [n.summaryChanged, n.bodyChanged, n.appIconChanged, n.imageChanged, n.actionsChanged]
                .forEach(s => s.connect(() => Qt.callLater(renewThis)));
        });
    }
    function dataOf(n) {
        const acc = Array.from(n.actions || []);
        return {
            app: n.appName || I18n.t("notifications.default_app"), title: n.summary || "", body: n.body || "", icon: iconOf(n),
            actions: acc.filter(x => x.identifier !== "default" && x.text).map(x => ({ id: x.identifier, text: x.text })),
            isDefault: acc.some(x => x.identifier === "default"),
            transient: n.transient, critical: n.urgency === NotificationUrgency.Critical, n: n
        };
    }
    // photo or image of the notification; if none, the app's icon (path, theme name or the one in its .desktop)
    function iconOf(n) {
        if (n.image) return n.image;
        const ic = n.appIcon || "";
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file://") || ic.startsWith("image://")) return ic;
        if (ic) { const r = Quickshell.iconPath(ic, true); if (r) return r; }
        const e = n.desktopEntry ? DesktopEntries.byId(n.desktopEntry) : null;
        if (e && e.icon) { const r = Quickshell.iconPath(e.icon, true); if (r) return r; }
        return "";
    }
    function renew(id) {
        const a = find(id);
        if (!a || !a.n) return;
        list = list.map(v => v.id === id ? Object.assign({}, v, dataOf(v.n), { time: Date.now(), read: false }) : v);
        if (showsPopup(find(id))) popups = [id].concat(popups.filter(e => e !== id)).slice(0, 3);
    }

    // ---------- what the user does ----------
    function markRead(id)   { list = list.map(a => a.id === id ? Object.assign({}, a, { read: true }) : a); dropPopup(id) }
    // click on the card: if the app has a main action (open the chat, the mail…), it is done
    function open(id) {
        const a = find(id);
        if (a && a.isDefault) action(id, "default"); else markRead(id);
    }
    function action(id, which) {
        const a = find(id);
        if (!a || !a.n) return;
        const x = Array.from(a.n.actions || []).find(v => v.identifier === which);
        markRead(id);
        if (x) x.invoke();               // if the notification is not "resident", Quickshell closes it → it leaves the list
    }
    function dismiss(id) {
        const a = find(id);
        drop(id);
        if (a && a.n) a.n.dismiss();
    }
    function clear() {
        const v = list;
        list = []; popups = [];
        v.forEach(a => { if (a.n) a.n.dismiss() });
    }
    function drop(id) { list = list.filter(a => a.id !== id); dropPopup(id) }
    function dropPopup(id) { popups = popups.filter(b => b !== id) }
    // the popup did its 5 s: it stays in the panel, except the "transient" ones (the app asked not to keep them)
    function expire(id) {
        dropPopup(id);
        const a = find(id);
        if (a && a.transient) { drop(id); if (a.n) a.n.expire() }
    }

    // ---------- system receiver (not in the test) ----------
    LazyLoader {
        active: !System.test
        NotificationServer {
            actionsSupported: true
            imageSupported: true
            persistenceSupported: true       // they are kept in the panel until read or deleted
            onNotification: n => notifications.fromSystem(n)
        }
    }

    // ---------- samples from the terminal (they also work outside the test) ----------
    IpcHandler {
        target: "notifications"
        function add(app: string, title: string, body: string): void { notifications.add(app, title, body) }
        function clear(): void { notifications.clear() }
        function doNotDisturb(active: bool): void { notifications.dnd = active }
    }
}
