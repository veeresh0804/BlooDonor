import type { isDeadToken, sendFcm } from "./fcm.ts";
import { reply, requireService, uuid } from "./http.ts";

type Kind = "emergency" | "override" | "community" | "resolved";
type Outcome =
  | "sent"
  | "skipped"
  | "retry"
  | "failed"
  | "unregistered"
  | "deferred";

interface NotificationDatabase {
  rpc(
    name: string,
    args: Record<string, unknown>,
  ): PromiseLike<{ data: unknown; error: unknown }>;
}

type CreateClient = (url: string, key: string) => NotificationDatabase;

interface WorkerDependencies {
  createClient: CreateClient;
  sendFcm: typeof sendFcm;
  isDeadToken: typeof isDeadToken;
}

interface Claim {
  delivery_id: string;
  lease_id: string;
}

interface Target {
  kind: Kind;
  request_id: string;
  device_token: string;
}

const deliveryEnabled = () => Deno.env.get("NOTIFICATIONS_ENABLED") === "true";

function openDatabase(createClient: CreateClient): NotificationDatabase {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
}

async function rpc(
  db: NotificationDatabase,
  name: string,
  args: Record<string, unknown>,
): Promise<unknown> {
  const { data, error } = await db.rpc(name, args);
  if (error) throw new Error("Notification database call failed");
  return data;
}

// During a staged rollout a delayed request may still reach an old route.
// Only the database triggers create events. Old routes cannot send pushes.
export function notificationHandler(
  kind: Kind,
  { createClient }: { createClient: CreateClient },
) {
  return async (req: Request): Promise<Response> => {
    const denied = requireService(req);
    if (denied) return denied;
    if (!deliveryEnabled()) {
      return reply({ error: "Notification delivery is disabled" }, 503);
    }
    const raw: unknown = await req.json().catch(() => null);
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
      return reply({ error: "Invalid JSON body" }, 400);
    }
    const { request_id, donor_id } = raw as Record<string, unknown>;
    const targeted = kind === "emergency" || kind === "override";
    if (!uuid(request_id) || (targeted && !uuid(donor_id))) {
      return reply({ error: "Invalid identifiers" }, 400);
    }
    try {
      const exists = await rpc(
        openDatabase(createClient),
        "notification_event_exists",
        {
          p_kind: kind,
          p_request_id: request_id,
          p_donor_id: targeted ? donor_id : null,
        },
      );
      return exists === true
        ? reply({ queued: true }, 202)
        : reply({ error: "Notification event not available" }, 404);
    } catch {
      return reply({ error: "Notification could not be processed" }, 503);
    }
  };
}

const messages = {
  emergency: { type: "emergency_request", title: "Blood donation request" },
  override: {
    type: "cooldown_override_request",
    title: "Blood donation request",
  },
  resolved: { type: "emergency_resolved", title: "Emergency resolved" },
  community: { type: "community_sos", title: "Community SOS" },
} as const;

async function deliver(
  db: NotificationDatabase,
  claim: Claim,
  deps: WorkerDependencies,
): Promise<Outcome> {
  const args = { p_delivery: claim.delivery_id, p_lease: claim.lease_id };
  const finish = async (
    outcome: Outcome,
    rejectedToken: string | null = null,
  ) => {
    await rpc(db, "finish_notification_delivery", {
      ...args,
      p_result: outcome,
      p_token: rejectedToken,
    });
    return outcome;
  };

  if (!deliveryEnabled()) return await finish("deferred");
  const rows = await rpc(db, "notification_delivery_target", args) as Target[];
  const target = rows[0];
  if (!target) return await finish("skipped");
  // Request state, recipient session, registration and preferences were read
  // immediately before this send. No network call can be atomic with logout.
  if (!deliveryEnabled()) return await finish("deferred");
  const message = messages[target.kind];
  let result: Awaited<ReturnType<typeof sendFcm>>;
  try {
    result = await deps.sendFcm({
      token: target.device_token,
      title: message.title,
      body: "Open BlooDonor for details.",
      data: { type: message.type, request_id: target.request_id },
      priority: target.kind === "emergency" || target.kind === "override"
        ? "high"
        : "normal",
    });
  } catch {
    return await finish("retry");
  }

  if (result.ok) return await finish("sent");
  if (deps.isDeadToken(result)) {
    return await finish("unregistered", target.device_token);
  }
  return await finish(
    result.status >= 500 || [401, 403, 408, 429].includes(result.status)
      ? "retry"
      : "failed",
  );
}

export function notificationWorker(deps: WorkerDependencies) {
  return async (req: Request): Promise<Response> => {
    const denied = requireService(req);
    if (denied) return denied;
    if (!deliveryEnabled()) {
      return reply({ error: "Notification delivery is disabled" }, 503);
    }
    try {
      const db = openDatabase(deps.createClient);
      const jobs = await rpc(db, "claim_notification_deliveries", {
        p_limit: 12,
      }) as Claim[];
      const counts = {
        sent: 0,
        skipped: 0,
        retry: 0,
        failed: 0,
        unregistered: 0,
        deferred: 0,
      };
      let unsettled = 0;
      for (let offset = 0; offset < jobs.length; offset += 6) {
        const batch = await Promise.allSettled(
          jobs.slice(offset, offset + 6).map((claim) =>
            deliver(db, claim, deps)
          ),
        );
        for (const job of batch) {
          if (job.status === "fulfilled") counts[job.value]++;
          // A failed DB acknowledgement leaves the lease recoverable. The
          // next worker can retry after it expires, including after a send.
          else unsettled++;
        }
      }
      return reply(
        { claimed: jobs.length, ...counts, unsettled },
        unsettled ? 503 : 200,
      );
    } catch {
      return reply({ error: "Notification outbox unavailable" }, 503);
    }
  };
}
