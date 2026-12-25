// For each "build us a game" enquiry from Before you blink: tells the team, and thanks the person.
// Called by the database with an enquiry's id. The id can't be guessed and each email sends once,
// so calling this address from outside does nothing. Uses the project's MAILGUN_API_KEY secret.
type Entry = { team: string[]; name: string; company?: string | null; phone?: string | null; email?: string | null; topics?: string[]; note?: string | null };
type Mail = { to: string; reply: string; subject: string; text: string; html?: string };

const env = (k: string) => Deno.env.get(k) ?? "";
const rpc = (fn: string, body: unknown) =>
  fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: env("SUPABASE_SERVICE_ROLE_KEY"), Authorization: `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
const US = "contactus@attributedata.com";
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
// Strangers type into this form, so web links are not passed on as links.
const plain = (s: string) => s.replace(/\b(?:https?:\/\/|www\.)\S+/gi, "[link removed]").replace(/([a-z0-9-])\.([a-z]{2,})/gi, "$1.\u200b$2");

function forTeam(e: Entry): Mail {
  const who = plain(e.name) + (e.company ? `, ${plain(e.company)}` : "");
  const rows = ([["Name", plain(e.name)], ["Company", plain(e.company ?? "")], ["Mobile", e.phone ?? ""], ["Email", e.email ?? ""],
    ["Interested in", plain((e.topics ?? []).join(", "))], ["Their idea", plain(e.note ?? "")]] as [string, string][]).filter(([, v]) => v);
  const next = e.email ? "Reply to this email to write to them." : "They left no email address, so please call or WhatsApp them.";
  const text = `${who} would like help building a game. They came from Before you blink.\n\n${rows.map(([k, v]) => `${k}: ${v}`).join("\n")}\n\n${next}\n`;
  const html = `<!DOCTYPE html><html lang="en"><body style="margin:0;background:#fff;color:#1d1330;font:16px/1.6 -apple-system,'Segoe UI',Roboto,Arial,sans-serif"><div style="max-width:560px;padding:20px 16px"><p style="margin:0 0 16px"><b>${esc(who)}</b> would like help building a game. They came from Before you blink.</p><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border-top:3px solid #ff6a3d;margin:0 0 20px">${rows.map(([k, v]) => `<tr><td valign="top" width="120" style="padding:9px 12px 9px 0;border-bottom:1px solid #e6e2ec">${k}</td><td valign="top" style="padding:9px 0;border-bottom:1px solid #e6e2ec">${esc(v).replace(/\n/g, "<br>")}</td></tr>`).join("")}</table><p style="margin:0">${next}</p></div></body></html>`;
  return { to: e.team.join(", "), reply: e.email ?? US, subject: `New game enquiry: ${who}`, text, html };
}

// Plain text on purpose, so it reads like a note from a person.
const forThem = (e: Entry): Mail => ({
  to: e.email!, reply: US, subject: "Thank you for saying hello",
  text: `Hi ${plain(e.name).trim()},

Thank you for saying hello, and for playing Before you blink. We'll read what you sent and get back to you.

Meanwhile, if there's anything you'd like to add, just reply to this email. An example you like, a date you're working towards, half an idea. It all helps.

Talk soon,
The team at Attribute Data

P.S. If you didn't write to us, someone may have typed your address by mistake. Tell us and we'll remove it.
`,
});

async function send(m: Mail) {
  let res = new Response("no domain", { status: 599 });
  for (const domain of env("MAILGUN_DOMAIN") ? [env("MAILGUN_DOMAIN")] : ["mg.attributedata.com", "attributedata.com"]) {
    const body = new FormData();
    const fields = { from: `Attribute Data <${US}>`, to: m.to, "h:Reply-To": m.reply, subject: m.subject.replace(/[\r\n]+/g, " ").slice(0, 150), text: m.text, "o:tracking": "no" };
    for (const [k, v] of Object.entries(fields)) body.set(k, v);
    if (m.html) body.set("html", m.html);
    res = await fetch(`https://api.mailgun.net/v3/${domain}/messages`, {
      method: "POST", headers: { Authorization: `Basic ${btoa(`api:${env("MAILGUN_API_KEY")}`)}` }, body, signal: AbortSignal.timeout(10000),
    }).catch((x) => new Response(String(x), { status: 599 }));
    if (res.ok || ![401, 403, 404].includes(res.status)) break;
  }
  return res;
}

// Claims one email in the database, sends it, and puts it back in the queue if that fails.
async function job(id: string, claim: string, release: string, write: (e: Entry) => Mail) {
  const claimed = await rpc(claim, { p_id: id });
  const entry: Entry | null = claimed.ok ? await claimed.json() : null;
  if (!entry) return "nothing to send";
  const sent = await send(write(entry));
  if (sent.ok) return "sent";
  await rpc(release, { p_id: id, p_error: `${sent.status} ${await sent.text()}` });
  console.error(claim, "not sent", sent.status);
  return "not sent";
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("", { status: 405 });
  const { id } = await req.json().catch(() => ({}));
  if (!/^[0-9a-f-]{36}$/.test(id ?? "")) return new Response("", { status: 400 });
  // Checked before claiming, so enquiries wait in the queue until the key is there.
  if (!env("MAILGUN_API_KEY")) return new Response("email is not set up", { status: 503 });
  const [team, person] = await Promise.all([
    job(id, "blink_claim", "blink_release", forTeam),
    job(id, "blink_claim_thanks", "blink_release_thanks", forThem),
  ]);
  const all = [team, person];
  return new Response(`team: ${team}, person: ${person}`, { status: all.includes("not sent") ? 502 : all.includes("sent") ? 200 : 404 });
});
