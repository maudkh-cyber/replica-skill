// BACKUP-05: bounded reads; never trust Content-Length or client metadata.
export const MAX_BACKUP_BYTES = 50 * 1024 * 1024;

export async function readExact(
  stream: ReadableStream<Uint8Array>, size: number,
): Promise<Uint8Array> {
  if (!Number.isSafeInteger(size) || size < 1 || size > MAX_BACKUP_BYTES) {
    throw new Error("invalid_size");
  }
  const bytes = new Uint8Array(size);
  const reader = stream.getReader();
  let offset = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (value.length > size - offset) throw new Error("size_mismatch");
      bytes.set(value, offset);
      offset += value.length;
    }
    if (offset !== size) throw new Error("size_mismatch");
    return bytes;
  } finally {
    await reader.cancel().catch(() => {});
    reader.releaseLock();
  }
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), b =>
    b.toString(16).padStart(2, "0")).join("");
}
