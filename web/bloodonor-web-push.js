// Loaded locally with the app shell. The Firebase SDK is fetched only when
// signed-in BlooDonor code enables or refreshes an opted-in browser.
(() => {
  const sdkBase = "https://www.gstatic.com/firebasejs/11.9.1/";
  let firebase;
  let registrationPromise;
  const routeListeners = new Set();
  const pendingRoutes = [];
  const allowedTypes = new Set([
    "emergency_request",
    "cooldown_override_request",
    "community_sos",
    "emergency_resolved",
  ]);

  function validRoute(value) {
    if (!value || typeof value !== "object") return null;
    const { type, request_id: requestId } = value;
    if (
      !allowedTypes.has(type) || typeof requestId !== "string" ||
      !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(requestId)
    ) return null;
    return { type, request_id: requestId };
  }

  function deliverRoute(value) {
    const route = validRoute(value);
    if (!route) return false;
    const now = Date.now();
    while (pendingRoutes.length && pendingRoutes[0].expiresAt <= now) {
      pendingRoutes.shift();
    }
    if (routeListeners.size) {
      for (const receive of routeListeners) {
        receive(route.type, route.request_id);
      }
    } else if (pendingRoutes.length < 8) {
      pendingRoutes.push({ route, expiresAt: now + 90_000 });
    }
    return true;
  }

  function clearPendingRoutes() {
    pendingRoutes.length = 0;
  }

  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.addEventListener("message", (event) => {
      const message = event.data;
      if (message?.channel !== "bloodonor-notification") return;
      if (deliverRoute(message.route)) {
        event.ports?.[0]?.postMessage({ received: true });
      }
    });
  }

  function available() {
    return window.isSecureContext &&
      "Notification" in window &&
      "serviceWorker" in navigator &&
      "locks" in navigator &&
      "PushManager" in window &&
      typeof window.bloodonorWebPush?.clearPendingRoutes === "function";
  }

  function load(config) {
    firebase ??= (async () => {
      const [appSdk, messagingSdk] = await Promise.all([
        import(sdkBase + "firebase-app.js"),
        import(sdkBase + "firebase-messaging.js"),
      ]);
      if (!await messagingSdk.isSupported()) {
        throw new Error("Browser notifications are not supported");
      }
      const app = appSdk.initializeApp(config, "bloodonor-web-push");
      return { messagingSdk, messaging: messagingSdk.getMessaging(app) };
    })().catch((error) => {
      firebase = undefined;
      throw error;
    });
    return firebase;
  }

  function registration(config) {
    registrationPromise ??= (async () => {
      const worker = new URL("firebase-messaging-sw.js", document.baseURI);
      for (const [key, value] of Object.entries(config)) {
        // Firebase browser identifiers are public. Never pass a session key
        // or a server credential in these parameters.
        worker.searchParams.set(key, value);
      }
      const scope = new URL("firebase-messaging-push-scope/", document.baseURI);
      const reg = await navigator.serviceWorker.register(worker, {
        scope: scope.href,
      });
      return waitForWorker(reg);
    })().catch((error) => {
      registrationPromise = undefined;
      throw error;
    });
    return registrationPromise;
  }

  function waitForWorker(reg) {
    // An existing registration can have yesterday's config active while a
    // new worker installs. The worker calls skipWaiting once it is installed.
    const pending = reg.installing ?? reg.waiting;
    if (!pending && reg.active) return Promise.resolve(reg);
    if (!pending) {
      return Promise.reject(new Error("Notification worker unavailable"));
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(
        () => finish("Notification worker timed out"),
        12000,
      );
      const inspect = () => {
        if (pending.state === "activated") finish();
        if (pending.state === "redundant") {
          finish("Notification worker unavailable");
        }
      };
      function finish(error) {
        clearTimeout(timer);
        pending.removeEventListener("statechange", inspect);
        if (error) reject(new Error(error));
        else resolve(reg);
      }
      pending.addEventListener("statechange", inspect);
      inspect();
    });
  }

  window.bloodonorWebPush = {
    available,
    clearPendingRoutes,
    permission: () => available() ? Notification.permission : "denied",
    exclusive: (operation) =>
      navigator.locks.request("bloodonor-browser-push", () => operation()),
    // Call directly inside the settings button handler to preserve the
    // browser's transient user activation.
    requestPermission: () => Notification.requestPermission(),
    listen: async (config, receive) => {
      try {
        const { messagingSdk, messaging } = await load(config);
        routeListeners.add(receive);
        const now = Date.now();
        const queued = pendingRoutes.splice(0);
        for (const item of queued) {
          if (item.expiresAt > now) {
            receive(item.route.type, item.route.request_id);
          }
        }
        const unsubscribeForeground = messagingSdk.onMessage(messaging, (payload) => {
          const { type, request_id: requestId } = payload.data ?? {};
          const route = validRoute({ type, request_id: requestId });
          if (route) receive(route.type, route.request_id);
        });
        return () => {
          routeListeners.delete(receive);
          unsubscribeForeground();
        };
      } catch (error) {
        routeListeners.delete(receive);
        throw error;
      }
    },
    token: async (config, vapidKey) => {
      const { messagingSdk, messaging } = await load(config);
      const serviceWorkerRegistration = await registration(config);
      // The SDK can ask for permission here if permission was revoked during
      // setup. Enabling it always happens explicitly in the settings UI.
      if (Notification.permission !== "granted") {
        throw new Error("Notification permission required");
      }
      return messagingSdk.getToken(messaging, {
        vapidKey,
        serviceWorkerRegistration,
      });
    },
  };
})();
