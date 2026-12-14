import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import {
  authenticatedRequest,
  clientReply,
  readClientInput,
} from "../_shared/client_request.ts";
import { uuid } from "../_shared/http.ts";
import { certificatePdf } from "./pdf.ts";

serve(async (req) => {
  try {
    const session = await authenticatedRequest(req);
    if (session instanceof Response) return session;
    const input = await readClientInput(req);
    const id = input?.certificate_id;
    if (!uuid(id)) {
      return clientReply({ error: "Invalid certificate identifier" }, 400);
    }
    const format = input?.format ?? "pdf";
    if (format !== "pdf" && format !== "print") {
      return clientReply({ error: "Invalid certificate format" }, 400);
    }
    const { userId, db } = session;
    const { data: profile, error: profileError } = await db
      .from("donor_profiles").select("id,users!inner(name,role)")
      .eq("user_id", userId).eq("users.role", "donor").maybeSingle();
    if (profileError) throw profileError;
    if (!profile) return clientReply({ error: "Certificate not found" }, 404);
    const { data: certificate, error: certificateError } = await db
      .from("donation_certificates")
      .select(
        "id,blood_group,donation_type,units_donated,hospital_name,city,donated_at,donor_responses!inner(status,donor_id)",
      )
      .eq("id", id).eq("donor_id", profile.id)
      .eq("donor_responses.status", "donated")
      .eq("donor_responses.donor_id", profile.id).maybeSingle();
    if (certificateError) throw certificateError;
    if (!certificate) {
      return clientReply({ error: "Certificate not found" }, 404);
    }
    if (
      !certificate.donated_at || !certificate.donation_type ||
      !certificate.units_donated
    ) {
      return clientReply({ error: "The donation record is incomplete" }, 409);
    }
    const donor = Array.isArray(profile.users)
      ? profile.users[0]
      : profile.users;
    const record = {
      donorName: donor?.name ?? "BlooDonor donor",
      hospitalName: certificate.hospital_name ?? "Not recorded",
      city: certificate.city ?? "Not recorded",
      bloodGroup: certificate.blood_group ?? "Not recorded",
      donatedAt: certificate.donated_at,
      donationType: certificate.donation_type,
      units: certificate.units_donated,
      certificateId: certificate.id,
    };
    if (format === "print") return clientReply({ record });

    // The donor can read only files within their own private folder.
    const path = `${userId}/${certificate.id}.pdf`;
    const pdf = certificatePdf(record);
    const { error: uploadError } = await db.storage.from(
      "donation-certificate-pdfs",
    )
      .upload(path, pdf, {
        contentType: "application/pdf",
        cacheControl: "0",
        upsert: true,
      });
    if (uploadError) throw uploadError;
    return clientReply({ path });
  } catch {
    return clientReply({ error: "Could not prepare the certificate" }, 503);
  }
});
