import { readExact, sha256Hex, MAX_BACKUP_BYTES } from "./backup_integrity.ts";

function stream(...chunks: number[][]): ReadableStream<Uint8Array> {
  return new ReadableStream({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(new Uint8Array(chunk));
      controller.close();
    },
  });
}
async function rejects(action: () => Promise<unknown>, message: string) {
  try {
    await action();
  } catch (error) {
    if (error instanceof Error && error.message === message) return;
    throw error;
  }
  throw new Error("Expected rejection: " + message);
}
Deno.test("SHA-256 known test vector", async () => {
  const hash = await sha256Hex(new TextEncoder().encode("abc"));
  if (hash !== "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") {
    throw new Error("Incorrect digest");
  }
});
Deno.test("read exact size across chunks", async () => {
  const bytes = await readExact(stream([1], [2,3]), 3);
  if (Array.from(bytes).join(",") !== "1,2,3") throw new Error("Wrong bytes");
});
Deno.test("reject truncated and oversized stream", async () => {
  await rejects(() => readExact(stream([1]), 2), "size_mismatch");
  await rejects(() => readExact(stream([1,2]), 1), "size_mismatch");
});
Deno.test("reject invalid manifest size before allocation", async () => {
  await rejects(() => readExact(stream(), MAX_BACKUP_BYTES + 1), "invalid_size");
  await rejects(() => readExact(stream(), 0), "invalid_size");
});
