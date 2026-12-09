import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Item {
    id: service

    property bool dnd: false
    property bool popoverOpen: false
    property var activeToasts: []
    property var receivedTimes: ({})

    readonly property int count: server.trackedNotifications.values.length
    readonly property bool hasCritical: {
        const vals = server.trackedNotifications.values;
        for (let i = 0; i < vals.length; i++) {
            if (vals[i] && vals[i].urgency === NotificationUrgency.Critical) return true;
        }
        return false;
    }
    readonly property var notifications: {
        const vals = server.trackedNotifications.values;
        const rev = [];
        for (let i = vals.length - 1; i >= 0; i--) {
            rev.push(vals[i]);
        }
        return rev;
    }

    onDndChanged: {
        if (dnd) {
            activeToasts = [];
        }
    }
    onPopoverOpenChanged: {
        if (popoverOpen) {
            activeToasts = [];
        }
    }

    function removeToast(notifId: int): void {
        activeToasts = activeToasts.filter(t => t.id !== notifId);
    }

    function setToastHovered(notifId: int, hovered: bool): void {
        const now = Date.now();
        activeToasts = activeToasts.map(t => {
            if (t.id !== notifId) return t;
            if (hovered) {
                const rem = t.expiresAt > 0 ? Math.max(1000, t.expiresAt - now) : 0;
                return {
                    id: t.id,
                    notif: t.notif,
                    expiresAt: t.expiresAt,
                    remainingMs: rem,
                    hovered: true
                };
            }
            return {
                id: t.id,
                notif: t.notif,
                expiresAt: t.remainingMs > 0 ? now + t.remainingMs : 0,
                remainingMs: t.remainingMs,
                hovered: false
            };
        });
    }

    function dismissToastAndNotification(notif): void {
        if (!notif) return;
        removeToast(notif.id);
        notif.dismiss();
    }

    function clearAll(): void {
        activeToasts = [];
        const vals = [...server.trackedNotifications.values];
        for (const n of vals) {
            n.dismiss();
        }
        receivedTimes = ({});
    }

    function toggleDnd(): void {
        dnd = !dnd;
    }

    function formatRelativeTime(notifId: int, nowMs: real): string {
        const ts = receivedTimes[notifId];
        if (!ts) return "now";
        const diffSec = Math.max(0, Math.floor((nowMs - ts) / 1000));
        if (diffSec < 60) return "now";
        const mins = Math.floor(diffSec / 60);
        if (mins < 60) return mins + "m";
        const hrs = Math.floor(mins / 60);
        if (hrs < 24) return hrs + "h";
        return Math.floor(hrs / 24) + "d";
    }

    function resolveIcon(notif): string {
        if (!notif) return "";
        if (notif.appIcon && notif.appIcon.length > 0) {
            return Quickshell.iconPath(notif.appIcon, "preferences-desktop-notifications");
        }
        if (notif.desktopEntry && notif.desktopEntry.length > 0) {
            const entry = DesktopEntries.byId(notif.desktopEntry);
            if (entry && entry.icon) {
                return Quickshell.iconPath(entry.icon, "preferences-desktop-notifications");
            }
        }
        return "";
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        bodyImagesSupported: true
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true
        inlineReplySupported: false

        onNotification: notification => {
            notification.tracked = true;

            const nextTimes = Object.assign({}, service.receivedTimes);
            nextTimes[notification.id] = Date.now();
            service.receivedTimes = nextTimes;

            notification.closed.connect(() => {
                service.removeToast(notification.id);
                const cleaned = Object.assign({}, service.receivedTimes);
                delete cleaned[notification.id];
                service.receivedTimes = cleaned;
            });

            if (service.dnd || service.popoverOpen) {
                return;
            }

            let timeoutMs = 3500;
            if (notification.urgency === NotificationUrgency.Critical) {
                timeoutMs = 6000;
            } else if (notification.urgency === NotificationUrgency.Low) {
                timeoutMs = 2500;
            } else if (notification.expireTimeout > 0 && notification.expireTimeout <= 6) {
                timeoutMs = Math.round(notification.expireTimeout * 1000);
            }

            const entry = {
                id: notification.id,
                notif: notification,
                timeoutMs: timeoutMs,
                expiresAt: Date.now() + timeoutMs,
                remainingMs: timeoutMs,
                hovered: false
            };

            const next = [entry].concat(service.activeToasts.filter(t => t.id !== notification.id));
            service.activeToasts = next.slice(0, 4);
        }
    }

    Timer {
        interval: 250
        repeat: true
        running: service.activeToasts.length > 0
        onTriggered: {
            const now = Date.now();
            const kept = [];
            const expiredTransient = [];
            let changed = false;

            for (const item of service.activeToasts) {
                if (!item.hovered && item.expiresAt > 0 && now >= item.expiresAt) {
                    changed = true;
                    if (item.notif && item.notif.transient) {
                        expiredTransient.push(item.notif);
                    }
                } else {
                    kept.push(item);
                }
            }

            if (changed) {
                service.activeToasts = kept;
                for (const n of expiredTransient) {
                    n.expire();
                }
            }
        }
    }

}
