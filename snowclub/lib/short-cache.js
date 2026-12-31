import { createHash } from "node:crypto";
import { get, put } from "@vercel/blob";
const path = (url) =>
  "links/v1/" + createHash("sha256").update(url).digest("hex") + ".json";
export async function known(url) {
  if (!process.env.BLOB_READ_WRITE_TOKEN) return null;
  try {
    const f = await get(path(url), { access: "private", useCache: false });
    if (!f) return null;
    const data = await new Response(f.stream).json();
    if (Date.now() - data.at < 30 * 86400000 && /^\d{5,14}$/.test(data.id))
      return data.id;
  } catch {}
  return null;
}
export async function remember(url, id) {
  if (!process.env.BLOB_READ_WRITE_TOKEN || !/^\d{5,14}$/.test(id)) return;
  await put(path(url), JSON.stringify({ at: Date.now(), id }), {
    access: "private",
    addRandomSuffix: false,
    allowOverwrite: true,
    contentType: "application/json",
  });
}
