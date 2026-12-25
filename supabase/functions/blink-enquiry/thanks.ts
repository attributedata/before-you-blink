// The thank-you email. The pictures are the game's own, served from the game's page (the email folder).
export const US = "contactus@attributedata.com";
const HOME = "https://attributedata.github.io/before-you-blink/";
export const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
// Strangers type into this form, and could type someone else's address, so web links are never passed on.
export const plain = (s: string) => s.replace(/\b(?:https?:\/\/|www\.)\S+/gi, "[link removed]").replace(/([a-z0-9-])\.([a-z]{2,})/gi, "$1.\u200b$2");

// Only the choices on the form are repeated back.
const FOR: Record<string, string> = { "Thanking clients": "thanking clients", "A team event": "a team event", "Training that sticks": "training that sticks", "A launch or campaign": "a launch or campaign" };
const list = (a: string[]) => a.length < 2 ? a.join("") : `${a.slice(0, -1).join(", ")} and ${a[a.length - 1]}`;

export function thanks(e: { name: string; email: string; topics?: string[]; note?: string | null }) {
  const name = plain(e.name).trim(), note = plain(e.note ?? "").trim(), uses = (e.topics ?? []).map((t) => FOR[t]).filter(Boolean);
  const what = uses.length ? `You're thinking of a game for ${list(uses)}.` : (e.topics ?? []).includes("Not sure yet") ? "You're not sure what the game is for yet. That's fine, we can work it out together." : "";
  const hello = "Thank you for saying hello, and for playing Before you blink. We'll read this properly and get back to you.";
  const more = "Meanwhile, if there's anything you'd like to add, just reply to this email. An example you like, a date you're working towards, half an idea. It all helps.";
  const ps = "P.S. If you didn't write to us, someone may have typed your address by mistake. Tell us and we'll remove it.";
  const text = [`Hi ${name},`, hello, [what, note && `${what ? "And you" : "You"} told us:\n\n"${note}"`].filter(Boolean).join(" "), more, "Talk soon,\nThe team at Attribute Data", ps].filter(Boolean).join("\n\n") + "\n";
  const p = (s: string, css = "") => `<p style="margin:0 0 18px;${css}">${s}</p>`;
  const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><meta name="color-scheme" content="light"></head>
<body style="margin:0;padding:0;background:#ffffff"><div style="display:none;max-height:0;overflow:hidden">We'll get back to you. Meanwhile, just reply if you'd like to add anything.</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="#ffffff"><tr><td align="center" style="padding:20px 12px">
<table role="presentation" width="560" cellpadding="0" cellspacing="0" style="width:100%;max-width:560px;text-align:left;color:#1d1330;font:17px/1.6 -apple-system,'Segoe UI',Roboto,Arial,sans-serif">
<tr><td bgcolor="#ff6a3d" style="border-radius:22px;overflow:hidden"><img src="${HOME}email/eye.gif" width="560" alt="The eye from Before you blink" style="display:block;width:100%;height:auto;border-radius:22px"></td></tr>
<tr><td style="padding:28px 8px 0">
<h1 style="margin:0 0 18px;font:900 32px/1.1 'Arial Black',Arial,sans-serif;color:#1d1330">Hi ${esc(name)},</h1>
${p(hello)}
${what ? p(esc(what)) : ""}
${note ? `${p(`${what ? "And you" : "You"} told us:`, "margin-bottom:8px;")}<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:0 0 20px"><tr><td bgcolor="#ffe27a" style="padding:16px 20px;border-radius:16px;color:#1d1330">&#8220;${esc(note).replace(/\n/g, "<br>")}&#8221;</td></tr></table>` : ""}
${p(esc(more))}
<img src="${HOME}email/games.png" width="544" alt="Toast, a mozzie and a kopi from the game" style="display:block;width:100%;height:auto;margin:6px 0 24px">
${p("Talk soon,<br>The team at Attribute Data")}
<a href="https://www.attributedata.com/"><img src="${HOME}email/logo.png" width="180" alt="Attribute Data" style="display:block;width:180px;height:auto;border:0;margin:4px 0 22px"></a>
${p(esc(ps), "font-size:14px;color:#5b5270;")}
</td></tr></table></td></tr></table></body></html>`;
  return { to: e.email, cc: e.email === US ? "" : US, reply: US, subject: "Thank you for saying hello", text, html };
}
