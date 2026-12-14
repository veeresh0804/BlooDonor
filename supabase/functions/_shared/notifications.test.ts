import assert from "node:assert/strict";
import test from "node:test";
import { isDeadToken, parseFcmResult } from "./fcm.ts";
import { notificationHandler, notificationWorker } from "./notifications.ts";

const id = "00000000-0000-4000-8000-000000000001";
const lease = "00000000-0000-4000-8000-000000000002";
const serviceKey = "fixture-server-key";
const deviceToken = "fixture-device-token";

function setup(options = {}) {
  let flag = options.disabled ? undefined : "true";
  globalThis.Deno = {
    env: {
      get: (name) => name === "NOTIFICATIONS_ENABLED" ? flag : serviceKey,
    },
  };
  const calls = [];
  const sends = [];
  const deps = {
    createClient: () => ({
      async rpc(name, args) {
        calls.push([name, args]);
        if (name === "notification_event_exists") {
          return { data: options.eventExists !== false, error: null };
        }
        if (name === "claim_notification_deliveries") {
          return { data: [{ delivery_id: id, lease_id: lease }], error: null };
        }
        if (name === "notification_delivery_target") {
          if (options.disableAfterLookup) flag = "false";
          return {
            data: options.stale ? [] : [{
              kind: options.kind ?? "emergency",
              request_id: id,
              device_token: deviceToken,
            }],
            error: null,
          };
        }
        assert.equal(name, "finish_notification_delivery");
        return {
          data: null,
          error: options.finishError ? { message: "private" } : null,
        };
      },
    }),
    isDeadToken,
    async sendFcm(message) {
      sends.push(message);
      if (options.transportError) {
        throw new Error("private provider diagnostic");
      }
      return options.result ?? { ok: true, status: 200 };
    },
  };
  const request = (body, auth = serviceKey) =>
    new Request("https://example.test", {
      method: "POST",
      headers: { Authorization: `Bearer ${auth}` },
      body,
    });
  return {
    calls,
    sends,
    finishArgs: () =>
      calls.find(([name]) => name === "finish_notification_delivery")?.[1],
    worker: (auth = serviceKey) =>
      notificationWorker(deps)(request("{}", auth)),
    event: (
      kind = "emergency",
      body = JSON.stringify({ request_id: id, donor_id: id }),
      auth = serviceKey,
    ) => notificationHandler(kind, deps)(request(body, auth)),
  };
}

for (const kind of ["emergency", "override", "community", "resolved"]) {
  test(`${kind} acknowledgment stays off until enabled and requires server authorization`, async () => {
    const fixture = setup({ disabled: true });
    assert.equal((await fixture.event(kind, "{}", "client-jwt")).status, 401);
    assert.equal((await fixture.event(kind, "{")).status, 503);
    assert.deepEqual(fixture.calls, []);
    assert.deepEqual(fixture.sends, []);
  });
}

test("the worker requires server authorization and starts disabled", async () => {
  const fixture = setup({ disabled: true });
  assert.equal((await fixture.worker("client-jwt")).status, 401);
  assert.equal((await fixture.worker()).status, 503);
  assert.deepEqual(fixture.calls, []);
  assert.deepEqual(fixture.sends, []);
});

test("request IDs and JSON are validated without database work", async () => {
  const fixture = setup();
  for (
    const body of [
      "{",
      "null",
      "[]",
      '"text"',
      "42",
      '{"request_id":"invalid"}',
    ]
  ) {
    assert.equal((await fixture.event("emergency", body)).status, 400);
  }
  assert.deepEqual(fixture.calls, []);
});

test("legacy routes acknowledge an existing event and cannot send", async () => {
  const fixture = setup();
  const response = await fixture.event(
    "community",
    JSON.stringify({
      request_id: id,
      patient_story: "private story",
      token: "client-selected token",
    }),
  );
  assert.equal(response.status, 202);
  assert.deepEqual(await response.json(), { queued: true });
  assert.deepEqual(fixture.calls, [[
    "notification_event_exists",
    { p_kind: "community", p_request_id: id, p_donor_id: null },
  ]]);
  assert.deepEqual(fixture.sends, []);
  assert.equal(
    (await setup({ eventExists: false }).event("community")).status,
    404,
  );
});

test("a stale request or revoked recipient causes a skip before contacting FCM", async () => {
  const fixture = setup({ stale: true });
  assert.equal((await fixture.worker()).status, 200);
  assert.deepEqual(fixture.sends, []);
  assert.equal(fixture.finishArgs().p_result, "skipped");
});

test("the worker sends a minimal push only to the revalidated installation", async () => {
  const fixture = setup({ kind: "community" });
  assert.equal((await fixture.worker()).status, 200);
  assert.deepEqual(fixture.sends, [{
    token: deviceToken,
    title: "Community SOS",
    body: "Open BlooDonor for details.",
    data: { type: "community_sos", request_id: id },
    priority: "normal",
  }]);
  assert.deepEqual(fixture.finishArgs(), {
    p_delivery: id,
    p_lease: lease,
    p_result: "sent",
    p_token: null,
  });
});

test("turning off the gate during target lookup defers delivery", async () => {
  const fixture = setup({ disableAfterLookup: true });
  assert.equal((await fixture.worker()).status, 200);
  assert.deepEqual(fixture.sends, []);
  assert.equal(fixture.finishArgs().p_result, "deferred");
});

test("the worker schedules a retry after transport or provider failure", async () => {
  for (
    const options of [
      { transportError: true },
      { result: { ok: false, status: 429 } },
      { result: { ok: false, status: 503 } },
    ]
  ) {
    const fixture = setup(options);
    const response = await fixture.worker();
    assert.equal(response.status, 200);
    assert.equal(fixture.finishArgs().p_result, "retry");
    assert.equal(
      (await response.text()).includes("private provider diagnostic"),
      false,
    );
  }
});

test("only a typed FCM UNREGISTERED result clears the exact rejected device token", async () => {
  const response = { ok: false, status: 404 };
  for (
    const raw of [
      { error: { status: "UNREGISTERED" } },
      { error: { details: [null, { errorCode: "UNREGISTERED" }] } },
      null,
    ]
  ) {
    const fixture = setup({ result: parseFcmResult(response, raw) });
    assert.equal((await fixture.worker()).status, 200);
    assert.equal(fixture.finishArgs().p_result, "failed");
    assert.equal(fixture.finishArgs().p_token, null);
  }
  const fixture = setup({
    result: parseFcmResult(response, {
      error: {
        details: [{
          "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
          errorCode: "UNREGISTERED",
        }],
      },
    }),
  });
  assert.equal((await fixture.worker()).status, 200);
  assert.equal(fixture.finishArgs().p_result, "unregistered");
  assert.equal(fixture.finishArgs().p_token, deviceToken);
});

test("a lost acknowledgement is reported without leaking provider or database details", async () => {
  const fixture = setup({ finishError: true });
  const response = await fixture.worker();
  assert.equal(response.status, 503);
  const result = await response.json();
  assert.equal(result.unsettled, 1);
  assert.equal(result.sent, 0);
});
