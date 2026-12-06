// Triage's introducer. It never sees screens, files or keys: a computer keeps one small WebSocket open here, and a
// phone that can't get in directly asks this server to introduce them. The computer answers with its fresh internet
// address and opens its router toward the phone; then the two talk straight to each other, encrypted end to end
// with the keys they made when they paired. Each computer is known only by a random 128-bit token it handed its
// paired phones, so nobody else can find it here.

const TOKEN = /^[0-9a-f]{32}$/;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const [, kind, token] = url.pathname.split("/");
    if (kind === "health") return json({ ok: true });
    if (!token || !TOKEN.test(token) || (kind !== "c" && kind !== "knock")) return json({ error: "Not found" }, 404);
    return env.DOOR.get(env.DOOR.idFromName(token)).fetch(req);
  },
};

export class Door {
  constructor(ctx) {
    this.ctx = ctx;
    this.waiting = new Map();          // knock number → resolve, while a phone waits for the computer's answer
    this.n = 0;
    // keep-alives are answered without waking this object (and without billing)
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(req) {
    const kind = new URL(req.url).pathname.split("/")[1];
    if (kind === "c") {
      if (req.headers.get("Upgrade") !== "websocket") return json({ error: "WebSocket only" }, 426);
      for (const old of this.ctx.getWebSockets()) try { old.close(1000, "replaced") } catch {}
      const [client, server] = Object.values(new WebSocketPair());
      // the home's current internet address, as Cloudflare sees the computer: useful when the router forwards ports
      server.serializeAttachment({ home: req.headers.get("CF-Connecting-IP") || null, since: Date.now() });
      this.ctx.acceptWebSocket(server);
      return new Response(null, { status: 101, webSocket: client });
    }
    if (req.method !== "POST") return json({ error: "POST only" }, 405);
    const ask = await req.json().catch(() => null);
    if (!ask || typeof ask.host !== "string" || !Number.isInteger(ask.port)) return json({ error: "Bad knock" }, 400);
    const [ws] = this.ctx.getWebSockets();
    if (!ws) return json({ error: "That computer isn't checked in. Make sure it's awake with Triage open." }, 404);
    const n = ++this.n;
    const answer = new Promise(resolve => {
      this.waiting.set(n, resolve);
      setTimeout(() => { if (this.waiting.delete(n)) resolve(null) }, 6000);
    });
    ws.send(JSON.stringify({ t: "knock", n, host: ask.host, port: ask.port }));
    const a = await answer;
    const home = ws.deserializeAttachment()?.home ?? null;
    if (!a) return json({ error: "The computer is checked in but didn't answer in time", home }, 504);
    return json({ host: a.host ?? home, port: a.port ?? null, home });
  }

  webSocketMessage(ws, msg) {
    let m; try { m = JSON.parse(msg) } catch { return }
    if (m?.t === "ready") { const r = this.waiting.get(m.n); if (r) { this.waiting.delete(m.n); r(m) } }
  }

  webSocketClose(ws) { try { ws.close() } catch {} }
}

const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } });
