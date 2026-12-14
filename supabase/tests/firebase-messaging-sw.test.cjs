const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const source = fs.readFileSync(
  path.join(__dirname, "../../web/firebase-messaging-sw.js"),
  "utf8",
);
const requestId = "00000000-0000-4000-8000-000000000001";

function harness({ existingApp = true } = {}) {
  const handlers = new Map();
  const messages = [];
  const focused = [];
  const app = {
    url: "https://example.test/",
    async focus() {
      focused.push(true);
    },
    postMessage(message, ports) {
      messages.push(message);
      ports[0].postMessage({ received: true });
      ports[0].close();
    },
  };
  const self = {
    location: { href: "https://example.test/firebase-messaging-sw.js" },
    addEventListener(name, handler) {
      handlers.set(name, handler);
    },
    clients: {
      async matchAll() {
        return existingApp ? [app] : [];
      },
      async openWindow(url) {
        assert.equal(url, "https://example.test/");
        return app;
      },
    },
  };
  vm.runInNewContext(source, {
    self,
    URL,
    Set,
    RegExp,
    MessageChannel,
    setTimeout,
    clearTimeout,
  });
  return { handlers, messages, focused };
}

async function click(h, data) {
  const pending = [];
  let closed = false;
  let stopped = false;
  h.handlers.get("notificationclick")({
    notification: {
      data,
      close() {
        closed = true;
      },
    },
    stopImmediatePropagation() {
      stopped = true;
    },
    waitUntil(promise) {
      pending.push(promise);
    },
  });
  await Promise.all(pending);
  assert.equal(closed, true);
  assert.equal(stopped, true);
}

test("background emergency clicks forward only the validated route", async () => {
  const h = harness();
  await click(h, { type: "emergency_request", request_id: requestId });
  assert.deepEqual(JSON.parse(JSON.stringify(h.messages)), [{
    channel: "bloodonor-notification",
    route: { type: "emergency_request", request_id: requestId },
  }]);
  assert.deepEqual(h.focused, [true]);
});

test("background SOS click opens the app and forwards its safe route", async () => {
  const h = harness({ existingApp: false });
  await click(h, { type: "community_sos", request_id: requestId });
  assert.equal(h.messages.length, 1);
  assert.equal(h.messages[0].route.type, "community_sos");
});

test("unknown notification kinds and malformed IDs never route", async () => {
  const h = harness();
  await click(h, { type: "community_sos", request_id: "not-a-uuid" });
  await click(h, { type: "private_patient_data", request_id: requestId });
  assert.deepEqual(h.messages, []);
});
