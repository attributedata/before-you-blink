// Emails the team about each "build us a game" enquiry from Before you blink.
// Called by the database with an enquiry's id. The id can't be guessed and each one sends once,
// so calling this address from outside does nothing. Uses the project's MAILGUN_API_KEY secret.
type Entry = { team: string[]; name: string; company?: string | null; phone?: string | null; email?: string | null; topics?: string[]; note?: string | null };

const env = (k: string) => Deno.env.get(k) ?? "";
const rpc = (fn: string, body: unknown) =>
  fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: env("SUPABASE_SERVICE_ROLE_KEY"), Authorization: `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
// Strangers type into this form, so web links are not passed on as links.
const plain = (s: string) => s.replace(/\b(?:https?:\/\/|www\.)\S+/gi, "[link removed]").replace(/([a-z0-9-])\.([a-z]{2,})/gi, "$1.\u200b$2");

async function send(e: Entry) {
  const who = plain(e.name) + (e.company ? `, ${plain(e.company)}` : "");
  const rows = ([["Name", plain(e.name)], ["Company", plain(e.company ?? "")], ["Mobile", e.phone ?? ""], ["Email", e.email ?? ""],
    ["Interested in", plain((e.topics ?? []).join(", "))], ["Their idea", plain(e.note ?? "")]] as [string, string][]).filter(([, v]) => v);
  const next = e.email ? "Reply to this email to write to them." : "They left no email address, so please call or WhatsApp them.";
  const text = `${who} would like help building a game. They came from Before you blink.\n\n${rows.map(([k, v]) => `${k}: ${v}`).join("\n")}\n\n${next}\n`;
  const html = `<!DOCTYPE html><html lang="en"><body style="margin:0;background:#fff;color:#1d1330;font:16px/1.6 -apple-system,'Segoe UI',Roboto,Arial,sans-serif"><div style="max-width:560px;padding:20px 16px"><p style="margin:0 0 16px"><b>${esc(who)}</b> would like help building a game. They came from Before you blink.</p><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border-top:3px solid #ff6a3d;margin:0 0 20px">${rows.map(([k, v]) => `<tr><td valign="top" width="120" style="padding:9px 12px 9px 0;border-bottom:1px solid #e6e2ec">${k}</td><td valign="top" style="padding:9px 0;border-bottom:1px solid #e6e2ec">${esc(v).replace(/\n/g, "<br>")}</td></tr>`).join("")}</table><p style="margin:0">${next}</p></div></body></html>`;
  let res = new Response("no domain", { status: 599 });
  for (const domain of env("MAILGUN_DOMAIN") ? [env("MAILGUN_DOMAIN")] : ["mg.attributedata.com", "attributedata.com"]) {
    const body = new FormData();
    const fields = { from: "Attribute Data <contactus@attributedata.com>", to: e.team.join(", "), "h:Reply-To": e.email ?? "contactus@attributedata.com",
      subject: `New game enquiry: ${who}`.replace(/[\r\n]+/g, " ").slice(0, 150), text, html, "o:tracking": "no" };
    for (const [k, v] of Object.entries(fields)) body.set(k, v);
    res = await fetch(`https://api.mailgun.net/v3/${domain}/messages`, {
      method: "POST", headers: { Authorization: `Basic ${btoa(`api:${env("MAILGUN_API_KEY")}`)}` }, body, signal: AbortSignal.timeout(10000),
    }).catch((x) => new Response(String(x), { status: 599 }));
    if (res.ok || ![401, 403, 404].includes(res.status)) break;
  }
  return res;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("", { status: 405 });
  const { id } = await req.json().catch(() => ({}));
  if (!/^[0-9a-f-]{36}$/.test(id ?? "")) return new Response("", { status: 400 });
  // Checked before claiming, so enquiries wait in the queue until the key is there.
  if (!env("MAILGUN_API_KEY")) return new Response("email is not set up", { status: 503 });
  const claimed = await rpc("blink_claim", { p_id: id });
  const entry: Entry | null = claimed.ok ? await claimed.json() : null;
  if (!entry) return new Response("nothing to send", { status: 404 });
  const sent = await send(entry);
  if (sent.ok) return new Response("sent");
  await rpc("blink_release", { p_id: id, p_error: `${sent.status} ${await sent.text()}` });
  console.error("enquiry not sent", sent.status);
  return new Response("not sent", { status: 502 });
});
