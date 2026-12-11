import { readExact, sha256Hex, MAX_BACKUP_BYTES } from "../_shared/backup_integrity.ts";

const BUCKET = "maker-stars-voice-backups";
const DRAFT_ID = /^[0-9]{13}-[a-f0-9]{32}$/;
const UUID = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;

function reply(status: number, result: string): Response {
  return Response.json({ status: result }, {
    status,
    headers: { "Cache-Control": "no-store" },
  });
}

Deno.serve(async (req) => {
  if (Deno.env.get("MS_BACKUP_UPLOAD_ENABLED") !== "true") return reply(503, "disabled");
  if (req.method !== "POST") return reply(405, "method_not_allowed");
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return reply(503, "unavailable");
  const auth = req.headers.get("Authorization");
  if (!auth || !/^Bearer [^\s]+$/.test(auth)) return reply(401, "unauthorized");

  // Draft ID only, never accept a client-selected bucket, path or owner.
  const draft = new URL(req.url).searchParams.get("draft_id");
  if (!draft || !DRAFT_ID.test(draft)) return reply(400, "invalid_draft");

  const userHeaders = { apikey: anon, Authorization: auth };
  const serverHeaders = { apikey: service, Authorization: "Bearer " + service };
  try {
    const identity = await fetch(url + "/auth/v1/user", {
      headers: userHeaders, signal: AbortSignal.timeout(15000),
    });
    if (!identity.ok) return reply(401, "unauthorized");
    const { id } = await identity.json();
    if (typeof id !== "string" || !UUID.test(id)) return reply(401, "unauthorized");

    // Shared server-side quota; fail closed if the limiter is unavailable.
    const slot = await fetch(url + "/rest/v1/rpc/maker_stars_take_backup_slot", {
      method: "POST",
      headers: { ...serverHeaders, "Content-Type": "application/json" },
      body: JSON.stringify({ p_user_id: id }),
      signal: AbortSignal.timeout(10000),
    });
    if (!slot.ok) return reply(503, "retryable_error");
    if (await slot.json() !== true) return reply(429, "rate_limited");

    const details = await fetch(url + "/rest/v1/rpc/maker_stars_backup_details", {
      method: "POST",
      headers: { ...userHeaders, "Content-Type": "application/json" },
      body: JSON.stringify({ p_draft_id: draft }),
      signal: AbortSignal.timeout(15000),
    });
    if (!details.ok) return reply(503, "retryable_error");
    const rows = await details.json();
    if (!Array.isArray(rows) || rows.length !== 1) return reply(404, "not_found");
    const manifest = rows[0];
    const size = Number(manifest.size_bytes);
    if (!["wav", "m4a"].includes(manifest.file_format) ||
        !Number.isSafeInteger(size) || size < 1 || size > MAX_BACKUP_BYTES ||
        typeof manifest.sha256 !== "string" ||
        !/^[a-f0-9]{64}$/.test(manifest.sha256)) {
      return reply(409, "invalid_manifest");
    }
    const key = id.toLowerCase() + "/" + draft + "." + manifest.file_format;
    // Only the trusted service can read an unverified object.
    // The bucket is private and direct client writes are blocked.
    const object = await fetch(url + "/storage/v1/object/authenticated/" +
      BUCKET + "/" + key, {
      headers: serverHeaders, signal: AbortSignal.timeout(60000),
    });
    if (!object.ok || !object.body) return reply(409, "upload_not_ready");
    let bytes: Uint8Array;
    try {
      bytes = await readExact(object.body, size);
    } catch (error) {
      if (error instanceof Error && error.message === "size_mismatch") {
        return reply(422, "integrity_failed");
      }
      return reply(503, "retryable_error");
    }
    const hash = await sha256Hex(bytes);
    if (hash !== manifest.sha256) return reply(422, "integrity_failed");

    const confirmed = await fetch(url + "/rest/v1/rpc/maker_stars_confirm_backup", {
      method: "POST",
      headers: { ...serverHeaders, "Content-Type": "application/json" },
      body: JSON.stringify({
        p_user_id: id, p_draft_id: draft, p_size_bytes: size, p_sha256: hash,
      }),
      signal: AbortSignal.timeout(15000),
    });
    if (!confirmed.ok || await confirmed.json() !== true) {
      return reply(503, "retryable_error");
    }
    return reply(200, "verified");
  } catch {
    // Do not leak credentials, storage paths, or database errors.
    return reply(503, "retryable_error");
  }
});
