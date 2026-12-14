import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import {
  authenticatedRequest,
  clientReply,
  readClientInput,
} from "../_shared/client_request.ts";
import { uuid } from "../_shared/http.ts";

// Fixed content avoids allowing the client to send arbitrary messages or
// including hospital details, medical information, or application identifiers.
const message =
  "BlooDonor: Your emergency contact asked you to check in. Please call them directly.";

serve(async (req) => {
  try {
    const session = await authenticatedRequest(req);
    if (session instanceof Response) return session;
    const input = await readClientInput(req);
    if (
      !input || !uuid(input.request_id) || !uuid(input.recipient_id) ||
      input.consent !== true
    ) {
      return clientReply(
        { error: "Select a recipient and confirm consent" },
        400,
      );
    }
    const account = Deno.env.get("FAMILY_SMS_TWILIO_ACCOUNT_SID");
    const apiKey = Deno.env.get("FAMILY_SMS_TWILIO_API_KEY_SID");
    const secret = Deno.env.get("FAMILY_SMS_TWILIO_API_KEY_SECRET");
    const service = Deno.env.get("FAMILY_SMS_TWILIO_MESSAGING_SERVICE_SID");
    if (
      Deno.env.get("FAMILY_SMS_ENABLED") !== "true" ||
      !account || !/^AC[0-9a-f]{32}$/i.test(account) ||
      !apiKey || !/^SK[0-9a-f]{32}$/i.test(apiKey) || !secret ||
      !service || !/^MG[0-9a-f]{32}$/i.test(service)
    ) {
      return clientReply({ error: "Family SMS is not available" }, 503);
    }
    const { db, userId } = session;
    const { data: claim, error } = await db.rpc("claim_family_sms", {
      p_user_id: userId,
      p_request_id: input.request_id,
      p_recipient_id: input.recipient_id,
    });
    if (error || !claim) throw error ?? new Error("Missing SMS claim");
    if (
      ["unavailable", "already_requested", "limited"].includes(claim.status)
    ) {
      return clientReply({ status: claim.status });
    }
    if (
      claim.status !== "claimed" || !uuid(claim.id) ||
      typeof claim.destination !== "string" ||
      !/^\+91[6-9]\d{9}$/.test(claim.destination)
    ) {
      throw new Error("Invalid SMS claim");
    }

    let state = "unconfirmed";
    let providerId: string | null = null;
    try {
      const result = await fetch(
        `https://api.twilio.com/2010-04-01/Accounts/${account}/Messages.json`,
        {
          method: "POST",
          headers: {
            "Authorization": `Basic ${btoa(`${apiKey}:${secret}`)}`,
            "Content-Type": "application/x-www-form-urlencoded",
          },
          body: new URLSearchParams({
            To: claim.destination,
            MessagingServiceSid: service,
            Body: message,
          }),
          signal: AbortSignal.timeout(8000),
          redirect: "error",
        },
      );
      if (result.ok) {
        const receipt = await result.json();
        if (
          typeof receipt.sid === "string" &&
          /^SM[0-9a-f]{32}$/i.test(receipt.sid) &&
          ["accepted", "queued", "sending", "sent", "delivered"].includes(
            receipt.status,
          )
        ) {
          state = "submitted";
          providerId = receipt.sid;
        }
      } else if (
        result.status >= 400 && result.status < 500 && result.status !== 408
      ) {
        state = "rejected";
      }
    } catch {
      // Transport ambiguity is retained. A repeat tap must not resend.
    }
    const settled = await db.rpc("settle_family_sms", {
      p_attempt_id: claim.id,
      p_state: state,
      p_provider_id: providerId,
    });
    return clientReply({
      status: settled.error || !settled.data ? "unconfirmed" : state,
    });
  } catch {
    return clientReply({ error: "Could not confirm the SMS request" }, 503);
  }
});
