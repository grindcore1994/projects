import { request } from "node:https";
import {
  createCipheriv,
  createDecipheriv,
  createHmac,
  randomBytes,
} from "node:crypto";
const topic = /^[a-f0-9]{40}$/;
export function channel(secret) {
  const key = Buffer.from(secret, "hex");
  if (key.length !== 32) throw Error("Invalid relay key");
  const inbox = createHmac("sha256", key)
    .update("snowclub:requests")
    .digest("hex")
    .slice(0, 40);
  function seal(data) {
    const iv = randomBytes(12),
      cipher = createCipheriv("aes-256-gcm", key, iv);
    return Buffer.concat([
      iv,
      cipher.update(JSON.stringify({ ...data, at: Date.now() })),
      cipher.final(),
      cipher.getAuthTag(),
    ]).toString("base64url");
  }
  function open(raw) {
    const buf = Buffer.from(raw, "base64url"),
      cipher = createDecipheriv("aes-256-gcm", key, buf.subarray(0, 12));
    cipher.setAuthTag(buf.subarray(-16));
    const data = JSON.parse(
      Buffer.concat([
        cipher.update(buf.subarray(12, -16)),
        cipher.final(),
      ]).toString(),
    );
    if (!(Math.abs(Date.now() - data.at) < 45000)) throw Error("Expired");
    return data;
  }
  async function send(name, data) {
    if (!topic.test(name)) throw Error("Bad target");
    await new Promise((resolve, reject) => {
      const body = seal(data);
      const req = request(
        "https://ntfy.sh/" + name,
        {
          method: "POST",
          agent: false,
          headers: {
            "Content-Length": Buffer.byteLength(body),
            "Content-Type": "text/plain",
            "X-Cache": "no",
            "X-Firebase": "no",
          },
          signal: AbortSignal.timeout(7000),
        },
        (res) => {
          res.resume();
          if (res.statusCode !== 200) reject(Error("relay " + res.statusCode));
          else resolve();
        },
      );
      req.on("error", reject);
      req.end(body);
    });
  }
  async function listen(name, signal, ready, onData) {
    if (!topic.test(name)) throw Error("Bad source");
    const r = await fetch("https://ntfy.sh/" + name + "/json", {
      signal,
      redirect: "error",
    });
    if (!r.ok) throw Error("listen " + r.status);
    let buf = "";
    for await (const part of r.body) {
      buf += Buffer.from(part).toString();
      const lines = buf.split("\n");
      buf = lines.pop();
      for (const line of lines) {
        if (!line) continue;
        const event = JSON.parse(line);
        if (event.event === "open") await ready();
        if (event.event !== "message") continue;
        let data;
        try {
          data = open(event.message);
        } catch {
          continue;
        }
        const answer = await onData(data);
        if (answer !== undefined) return answer;
      }
    }
  }
  return { inbox, send, listen };
}
export async function macResolve(url) {
  if (!process.env.OZON_RELAY_KEY) return null;
  const code = url.match(
    /^https:\/\/ozon\.ru\/((?:t|s)\/[a-zA-Z0-9_-]{2,150})$/,
  )?.[1];
  if (!code) return null;
  try {
    const ch = channel(process.env.OZON_RELAY_KEY),
      reply = randomBytes(20).toString("hex");
    return await ch.listen(
      reply,
      AbortSignal.timeout(22000),
      () => ch.send(ch.inbox, { code, reply }),
      (d) =>
        d.reply === reply && d.code === code
          ? /^\d{5,14}$/.test(d.id)
            ? d.id
            : null
          : undefined,
    );
  } catch {
    return null;
  }
}
