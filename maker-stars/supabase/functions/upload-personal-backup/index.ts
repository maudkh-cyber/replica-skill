import { readExact, sha256Hex, MAX_BACKUP_BYTES } from "../_shared/backup_integrity.ts";

const BUCKET = "maker-stars-voice-backups";
const DRAFT = /^[0-9]{13}-[a-f0-9]{32}$/;
const UUID = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
function reply(status: number, result: string) {
  return Response.json({status: result}, {status, headers: {"Cache-Control": "no-store"}});
}

Deno.serve(async (req) => {
  // Explicit staging feature gate: disabled unless a deployment operator enables it.
  if (Deno.env.get("MS_BACKUP_UPLOAD_ENABLED") !== "true") return reply(503, "disabled");
  if (req.method !== "POST") return reply(405, "method_not_allowed");
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return reply(503, "unavailable");
  const auth = req.headers.get("Authorization");
  if (!auth || !/^Bearer [^\s]+$/.test(auth)) return reply(401, "unauthorized");
  const draft = new URL(req.url).searchParams.get("draft_id");
  if (!draft || !DRAFT.test(draft) || !req.body) return reply(400, "invalid_request");
  const userHeaders = {apikey: anon, Authorization: auth};
  const serverHeaders = {apikey: service, Authorization: "Bearer " + service};
  try {
    const identity = await fetch(url + "/auth/v1/user", {
      headers: userHeaders, signal: AbortSignal.timeout(15000),
    });
    if (!identity.ok) return reply(401, "unauthorized");
    const {id} = await identity.json();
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

    const lookup = await fetch(url + "/rest/v1/rpc/maker_stars_backup_details", {
      method: "POST", headers: {...userHeaders, "Content-Type": "application/json"},
      body: JSON.stringify({p_draft_id: draft}), signal: AbortSignal.timeout(15000),
    });
    if (!lookup.ok) return reply(503, "retryable_error");
    const rows = await lookup.json();
    if (!Array.isArray(rows) || rows.length !== 1) return reply(404, "reservation_required");
    const manifest = rows[0];
    const size = Number(manifest.size_bytes);
    if (!Number.isSafeInteger(size) || size < 1 || size > MAX_BACKUP_BYTES ||
        !["wav", "m4a"].includes(manifest.file_format) ||
        typeof manifest.sha256 !== "string" || !/^[a-f0-9]{64}$/.test(manifest.sha256)) {
      return reply(409, "invalid_manifest");
    }
    if (manifest.verified_at) return reply(200, "already_verified");

    let bytes: Uint8Array;
    try {
      bytes = await readExact(req.body, size);
    } catch (error) {
      return error instanceof Error && error.message === "size_mismatch"
        ? reply(422, "integrity_failed") : reply(503, "retryable_error");
    }
    if (await sha256Hex(bytes) !== manifest.sha256) return reply(422, "integrity_failed");

    // The path is derived exclusively from authenticated identity and immutable manifest.
    // No overwrite, no signed upload capability, no direct writes from mobile.
    const key = id.toLowerCase() + "/" + draft + "." + manifest.file_format;
    const upload = await fetch(url + "/storage/v1/object/" + BUCKET + "/" + key, {
      method: "POST",
      headers: {...serverHeaders, "Content-Type": manifest.file_format === "wav"
        ? "audio/wav" : "audio/mp4", "x-upsert": "false"},
      body: bytes,
      signal: AbortSignal.timeout(60000),
    });
    if (upload.ok) return reply(202, "verification_required");
    // A previous attempt may have completed before its response was lost.
    // Never mark verified on upload or conflict. The independent verifier
    // must re-read the stored bytes. Non-conflict failures remain retryable.
    if (upload.status === 400 || upload.status === 409) {
      return reply(409, "check_existing_then_retry");
    }
    return reply(503, "retryable_error");
  } catch {
    return reply(503, "retryable_error");
  }
});
