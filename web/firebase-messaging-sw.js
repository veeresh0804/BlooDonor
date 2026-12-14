// The base path is fixed by the app's same-origin service worker registration.
// A notification click opens BlooDonor without putting request data in a URL.
self.addEventListener("notificationclick", (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  event.waitUntil((async () => {
    const appUrl = new URL("./", self.location.href);
    const details = event.notification.data;
    const allowedTypes = new Set([
      "emergency_request",
      "cooldown_override_request",
      "community_sos",
      "emergency_resolved",
    ]);
    const requestId = details?.request_id;
    const type = details?.type;
    const route = typeof type === "string" && allowedTypes.has(type) &&
        typeof requestId === "string" &&
        /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(requestId)
      ? { type, request_id: requestId }
      : null;
    const windows = await self.clients.matchAll({
      type: "window",
      includeUncontrolled: true,
    });
    const app = windows.find((client) => {
      const pageUrl = new URL(client.url);
      return pageUrl.origin === appUrl.origin &&
        pageUrl.pathname === appUrl.pathname;
    });
    if (app) {
      await app.focus();
      if (route) await sendRoute(app, route);
    } else {
      const opened = await self.clients.openWindow(appUrl.href);
      if (opened && route) await sendRoute(opened, route);
    }
  })());
});

// A newly opened tab may not have loaded the app bridge when openWindow returns.
// Retry briefly until that bridge acknowledges the allowlisted route. No details
// or request identifiers are placed in a URL.
async function sendRoute(client, route) {
  for (let attempt = 0; attempt < 50; attempt++) {
    const channel = new MessageChannel();
    const acknowledged = new Promise((resolve) => {
      const timer = setTimeout(() => resolve(false), 100);
      channel.port1.onmessage = () => {
        clearTimeout(timer);
        resolve(true);
      };
    });
    try {
      client.postMessage({ channel: "bloodonor-notification", route }, [
        channel.port2,
      ]);
    } catch {
      channel.port1.close();
      return;
    }
    if (await acknowledged) {
      channel.port1.close();
      return;
    }
    channel.port1.close();
  }
}

const publicConfig = new URL(self.location.href).searchParams;
const apiKey = publicConfig.get("apiKey");
const projectId = publicConfig.get("projectId");
const messagingSenderId = publicConfig.get("messagingSenderId");
const appId = publicConfig.get("appId");
if (apiKey && projectId && messagingSenderId && appId) {
  self.addEventListener(
    "install",
    (event) => event.waitUntil(self.skipWaiting()),
  );
  importScripts(
    "https://www.gstatic.com/firebasejs/11.9.1/firebase-app-compat.js",
  );
  importScripts(
    "https://www.gstatic.com/firebasejs/11.9.1/firebase-messaging-compat.js",
  );
  firebase.initializeApp({ apiKey, projectId, messagingSenderId, appId });
  // FCM displays the existing generic notification payload in the background.
  // Do not show a second notification from an onBackgroundMessage callback.
  firebase.messaging();
}
