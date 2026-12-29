// Email a school forwards to its Godview address (docs/school-email.md). The
// godview-mail worker posts each one here as it came, with
//   x-mail-secret: the MAIL_SECRET secret    x-mail-to: the address
// It is kept in school_mail for the right AI employee; people do the rest.
//   200 kept (or left out on purpose), 404 no such address, 413 too big;
//   anything else and the sender tries again later.
// The database posts { clean: true } once a day (x-push-secret): junk goes
// after 7 days, what was dealt with after a year.
//
// Bank mail never reaches an AI (_shared/mail.js). The rest is asked of Groq,
// then Claude. With no answer it waits under "to sort" with its own subject.
//
// Deploy with:
//   npx supabase functions deploy mail-in
// Needs MAIL_SECRET, PUSH_SECRET, GROQ_API_KEY, ANTHROPIC_API_KEY.

import { createClient } from "jsr:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk@0.133.0";
import PostalMime from "npm:postal-mime@4.2.1";
import { groqJson } from "../_shared/groq.ts";
import { byRule, checked, gmailCode, isSecret, keepFiles, line, question, SCHEMA, senderConfirmed, SYSTEM, textOf, tidy } from "../_shared/mail.js";

const MODEL = Deno.env.get("AI_MODEL") || "claude-sonnet-5-5";
const BIGGEST = 15 * 1024 * 1024;
const A_DAY = 200; // for one school
const BUCKET = "school-mail";

const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });

// Compared in constant time. An unset secret matches nothing.
function same(given: string | null, secret: string | undefined) {
  if (!secret || given?.length !== secret.length) return false;
  let diff = 0;
  for (let i = 0; i < secret.length; i++) diff |= given.charCodeAt(i) ^ secret.charCodeAt(i);
  return diff === 0;
}
// deno-lint-ignore no-explicit-any
const must = ({ data, error }: any) => {
  if (error) throw new Error(error.message);
  return data;
};

type Mail = { from: string; fromName: string; subject: string; text: string; confirmed: boolean };
type Kept = { name: string; type: string; content: ArrayBuffer };

// The first PDF's words: notices often say everything there
async function pdfText(files: Kept[]) {
  const pdf = files.find((f) => f.type === "application/pdf" && f.content.byteLength < 2_000_000);
  if (!pdf) return "";
  try {
    const { extractText, getDocumentProxy } = await import("npm:unpdf@2.2.3");
    const { text } = await extractText(await getDocumentProxy(new Uint8Array(pdf.content.slice(0))), { mergePages: true });
    return tidy(String(text)).slice(0, 5000);
  } catch (err) {
    console.log(`pdf ${String(err).slice(0, 120)}`); // locked, or a scan
    return "";
  }
}

async function ask(content: string): Promise<unknown> {
  const quick = await groqJson({ system: SYSTEM, messages: [{ role: "user", content }], schema: SCHEMA, name: "mail", maxTokens: 1500, minTokens: 500, timeoutMs: 20000 });
  if (quick) return quick.json;
  try {
    const anthropic = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY") });
    const message = (await anthropic.beta.messages.create({
      model: MODEL,
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      system: SYSTEM,
      output_config: { format: { type: "json_schema", schema: SCHEMA } },
      messages: [{ role: "user", content }],
    } as unknown as Parameters<typeof anthropic.beta.messages.create>[0])) as unknown as Anthropic.Message;
    if (message.stop_reason !== "end_turn") return null;
    const text = message.content.find((b) => b.type === "text");
    return JSON.parse(text && text.type === "text" ? text.text : "");
  } catch (err) {
    console.log(`claude ${String(err).slice(0, 200)}`);
    return null;
  }
}

// After the answer to the worker: a slow or failed look loses nothing
async function sort(id: string, mail: Mail, files: Kept[]) {
  const attached = await pdfText(files);
  const today = new Date(Date.now() + 5.5 * 36e5).toISOString().slice(0, 10);
  const got = checked(await ask(question(mail, attached, today)), mail, attached, today);
  // Only while nobody has touched it
  if (got) must(await db.from("school_mail").update(got).eq("id", id).eq("state", "new").eq("sorted", false));
}

async function clean() {
  const day = 864e5, before = (days: number) => new Date(Date.now() - days * day).toISOString();
  const old = [
    ...must(await db.from("school_mail").select("id, files").eq("kind", "junk").lt("moved_at", before(7)).limit(500)),
    ...must(await db.from("school_mail").select("id, files").eq("state", "done").lt("moved_at", before(365)).limit(500)),
  ];
  const paths = old.flatMap((m) => m.files.map((f: { path: string }) => f.path));
  for (let i = 0; i < paths.length; i += 100) must(await db.storage.from(BUCKET).remove(paths.slice(i, i + 100)));
  for (let i = 0; i < old.length; i += 100) must(await db.from("school_mail").delete().in("id", old.slice(i, i + 100).map((m) => m.id)));
  return old.length;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "method" }, 405);
  if (same(req.headers.get("x-push-secret"), Deno.env.get("PUSH_SECRET"))) return reply({ cleaned: await clean() });
  if (!same(req.headers.get("x-mail-secret"), Deno.env.get("MAIL_SECRET"))) return reply({ error: "secret" }, 401);

  const [name, at] = (req.headers.get("x-mail-to") ?? "").toLowerCase().split("@");
  if (at !== "godview.in" || !/^[a-z]+-[0-9a-f]{8}$/.test(name)) return reply({ error: "address" }, 404);
  const box = must(await db.from("school_inboxes").select("school_id, school:schools(plan)").eq("address", name).maybeSingle());
  if (box?.school?.plan !== "premium") return reply({ error: "address" }, 404);
  const school = box.school_id;

  const raw = new Uint8Array(await req.arrayBuffer());
  if (raw.byteLength > BIGGEST) return reply({ error: "big" }, 413);
  const parsed = await PostalMime.parse(raw);
  const mail: Mail = {
    from: (parsed.from?.address ?? "").toLowerCase().slice(0, 200),
    fromName: line(parsed.from?.name, 80),
    subject: line(parsed.subject, 200),
    text: tidy(parsed.text?.trim() ? parsed.text : textOf(parsed.html ?? "")),
    confirmed: senderConfirmed(new TextDecoder().decode(raw.subarray(0, 100_000))),
  };

  const code = gmailCode(mail);
  if (code) {
    must(await db.from("school_inboxes").update({ code: code.code, code_for: code.who, code_at: new Date().toISOString() }).eq("school_id", school));
    return reply({ code: true });
  }
  if (isSecret(mail)) return reply({ skipped: true });

  const { count, error } = await db.from("school_mail").select("id", { count: "exact", head: true }).eq("school_id", school).gt("at", new Date(Date.now() - 864e5).toISOString());
  if (error) throw new Error(error.message);
  if ((count ?? 0) >= A_DAY) return reply({ error: "many" }, 429);

  const files = keepFiles((parsed.attachments ?? []) as never[]) as Kept[];
  const rule = byRule({ from: mail.from, subject: mail.subject, files });
  const print = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", raw)), (b) => b.toString(16).padStart(2, "0")).join("");
  const id = crypto.randomUUID();
  const row = {
    id,
    school_id: school,
    message_id: (parsed.messageId || print).slice(0, 300),
    from_name: mail.fromName,
    from_email: mail.from,
    confirmed: mail.confirmed,
    subject: mail.subject,
    title: line(mail.subject, 110) || "No subject",
    body: mail.text,
    ...(rule ?? {}),
  };
  const { error: twice } = await db.from("school_mail").insert(row);
  if (twice?.code === "23505") return reply({ again: true });
  if (twice) throw new Error(twice.message);
  const kept: { name: string; path: string }[] = [];
  try {
    for (const [i, f] of files.entries()) {
      const path = `${school}/${id}/${i + 1}.${f.name.split(".").pop()!.toLowerCase()}`;
      must(await db.storage.from(BUCKET).upload(path, f.content, { contentType: f.type }));
      kept.push({ name: f.name, path });
    }
    if (kept.length) must(await db.from("school_mail").update({ files: kept }).eq("id", id));
  } catch (err) {
    // Nothing half kept: the sender tries again
    if (kept.length) await db.storage.from(BUCKET).remove(kept.map((f) => f.path));
    await db.from("school_mail").delete().eq("id", id);
    throw err;
  }
  if (!rule) {
    // @ts-ignore: provided by Supabase
    EdgeRuntime.waitUntil(sort(id, mail, files).catch((err) => console.log(`sort ${String(err).slice(0, 200)}`)));
  }
  return reply({ kept: true });
});
