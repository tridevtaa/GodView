// The schools' WhatsApp numbers (docs/whatsapp.md). Meta posts what parents
// write here, signed with our app's secret; it's kept in wa_messages, sorted
// to the AI employee it's for, and an answer is got ready. Nothing goes out
// that a person at the school didn't press Send on.
//   GET   Meta checking the address: WHATSAPP_VERIFY_TOKEN
//   POST  from Meta (x-hub-signature-256: WHATSAPP_APP_SECRET), or from the
//         database (x-push-secret):
//           { send: true }    what is waiting to be sent
//           { draft: chat }   another answer, after it was given to someone else
//           { connect: id }   a new number: registers it, asks for the reminders
//           { clean: true }   once a day: old chats go, reminders are looked at
//
// Groq gets the answer ready, then Claude; the school's own person decides.
//
// Deploy with:
//   npx supabase functions deploy whatsapp
// Needs WHATSAPP_TOKEN (a system user's, for our Meta app), WHATSAPP_APP_SECRET,
// WHATSAPP_VERIFY_TOKEN, PUSH_SECRET, GROQ_API_KEY, ANTHROPIC_API_KEY.

import { createClient } from "jsr:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk@0.133.0";
import { groqJson } from "../_shared/groq.ts";
import { again, answerShape, answerSystem, byRule, checked, fallback, fileOf, jobOf, offersOf, ours, problem, read, saysStart, saysStop, sendBody, signedBy, sortAsk, templateAsk, templateName, templateState, turns, wantsAnswer } from "../_shared/whatsapp.js";

const META = "https://graph.facebook.com/v27.0";
const MODEL = Deno.env.get("AI_MODEL") || "claude-sonnet-5-5";
const BUCKET = "school-whatsapp";
const BIGGEST = 16 * 1024 * 1024;
const PAUSE = 5000; // people write in short pieces: the answer is to all of them
const AN_HOUR = 30; // messages from one person that get an answer ready

const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });
const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));
// deno-lint-ignore no-explicit-any
type Row = Record<string, any>;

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
const later = (work: Promise<unknown>) => {
  // @ts-ignore: provided by Supabase
  EdgeRuntime.waitUntil(work.catch((err) => console.log(`later ${String(err).slice(0, 200)}`)));
};

class MetaError extends Error {
  constructor(public code: number, message: string) {
    super(message);
  }
}
async function meta(path: string, body?: unknown): Promise<Row> {
  const res = await fetch(`${META}/${path}`, {
    method: body ? "POST" : "GET",
    signal: AbortSignal.timeout(20000),
    headers: { Authorization: `Bearer ${Deno.env.get("WHATSAPP_TOKEN")}`, "Content-Type": "application/json" },
    body: body ? JSON.stringify(body) : undefined,
  });
  const got = await res.json().catch(() => ({}));
  if (!res.ok || got.error) throw new MetaError(Number(got.error?.code ?? (res.status >= 500 ? 2 : -1)), String(got.error?.error_data?.details ?? got.error?.message ?? res.status).slice(0, 200));
  return got;
}

// ------------------------------------------------------------------ the AI

async function ask(name: string, system: string, messages: { role: "user" | "assistant"; content: string }[], schema: Record<string, unknown>): Promise<Row | null> {
  const quick = await groqJson({ system, messages, schema, name, maxTokens: 1500, minTokens: 400, timeoutMs: 20000 });
  if (quick) return quick.json as Row;
  try {
    const anthropic = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY") });
    const message = (await anthropic.beta.messages.create({
      model: MODEL,
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      system,
      output_config: { format: { type: "json_schema", schema } },
      messages,
    } as unknown as Parameters<typeof anthropic.beta.messages.create>[0])) as unknown as Anthropic.Message;
    if (message.stop_reason !== "end_turn") return null;
    const text = message.content.find((b) => b.type === "text");
    return JSON.parse(text && text.type === "text" ? text.text : "");
  } catch (err) {
    console.log(`claude ${String(err).slice(0, 200)}`);
    return null;
  }
}

// push-message wants a sign-in key as well as our secret
async function tell(chat: string) {
  const key = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const res = await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/push-message`, {
    method: "POST",
    signal: AbortSignal.timeout(20000),
    headers: { "Content-Type": "application/json", apikey: key, Authorization: `Bearer ${key}`, "x-push-secret": Deno.env.get("PUSH_SECRET") ?? "" },
    body: JSON.stringify({ chat }),
  });
  if (!res.ok) throw new Error(`push ${res.status}`);
  await res.body?.cancel();
}

// Gives the chat to the right one, tells the office, and gets the answer
// ready. keep: a person chose who it's for.
async function prepare(chat: string, message: string | null, keep = false) {
  if (message) await wait(PAUSE);
  const talk = (must(await db.from("wa_messages").select("id, out, kind, body, file, at, state").eq("chat_id", chat).or("job.is.null,job.neq.brief").order("at", { ascending: false }).order("id", { ascending: false }).limit(12)) as Row[]).reverse();
  const last = talk.at(-1);
  if (!last || last.out || (message && last.id !== message)) return; // they are still writing: the next one does it
  const c = must(await db.from("wa_chats").select("school_id, role, waiting, last_in").eq("id", chat).single()) as Row;
  if (!c.waiting) return;
  const staff = must(await db.from("ai_staff").select("role, name").eq("school_id", c.school_id).eq("status", "working")) as Row[];
  const working = staff.map((s) => s.role as string);
  // (Without the briefs: their figures aren't for everyone who may answer.)
  // What is still to be answered, without the thank-yous
  const fresh = talk.slice(talk.findLastIndex((m) => m.out) + 1).filter((m) => wantsAnswer(m as { kind: string; body: string }));
  const text = fresh.map((m) => m.body).filter(Boolean).join("\n").slice(0, 3000);
  const hour = must(await db.from("wa_messages").select("id").eq("chat_id", chat).eq("out", false).gt("at", new Date(Date.now() - 36e5).toISOString()).limit(AN_HOUR)) as Row[];
  const busy = hour.length >= AN_HOUR;

  let role: string | null = working.includes(c.role) ? c.role : null;
  if (!keep) {
    role = byRule(text, working) as string | null;
    if (!role && working.length > 1 && text && !busy) {
      const { schema, system } = sortAsk(working, c.role);
      const got = await ask("sort", system, [{ role: "user", content: `<message>\n${text}\n</message>` }], schema);
      if (working.includes(got?.role)) role = got!.role;
    }
    role ??= fallback(working, c.role);
    must(await db.from("wa_chats").update({ role }).eq("id", chat).eq("waiting", true));
  }
  // The owner and the admins hear of it once
  later(tell(chat));
  if (!role || !text || busy) return;
  const who = staff.find((s) => s.role === role)!;
  const { desk } = must(await db.from("ai_roles").select("desk").eq("role", role).single()) as Row;
  const sign = `${who.name}, ${desk}`;
  const facts = must(await db.rpc("wa_facts", { p_chat: chat }));
  const offers = role === "accountant" ? offersOf(must(await db.rpc("wa_offers", { p_chat: chat }))) : [];
  const got = await ask("answer", answerSystem(sign, facts, offers), turns(talk) as { role: "user" | "assistant"; content: string }[], answerShape(offers));
  const draft = checked(got, sign, `${JSON.stringify(facts)}\n${offers.map((o) => o.says).join("\n")}\n${talk.map((m) => m.body).join("\n")}`);
  if (draft) must(await db.rpc("wa_draft", { p_chat: chat, p_message: last.id, p_draft: draft, p_offer: offers.find((o) => o.key === got?.attach)?.offer ?? null }));
}

// ------------------------------------------------------------- what comes in

const HOME = /(^|\.)(fbsbx\.com|facebook\.com|whatsapp\.net)$/; // our sign-in goes nowhere else
async function keep(school: string, chat: string, message: string, number: string, kind: string, media: { id: string; type: string; name: string }) {
  if (!/^\d+$/.test(media.id)) return;
  const about = await meta(`${media.id}?phone_number_id=${number}`);
  const file = fileOf(kind, String(about.mime_type ?? media.type).split(";")[0].trim().toLowerCase(), media.name);
  const url = new URL(about.url);
  if (!file || Number(about.file_size) > BIGGEST || url.protocol !== "https:" || !HOME.test(url.hostname)) return;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${Deno.env.get("WHATSAPP_TOKEN")}` }, signal: AbortSignal.timeout(40000) });
  if (!res.ok) throw new Error(`file ${res.status}`);
  const bytes = await res.arrayBuffer();
  if (bytes.byteLength > BIGGEST) return;
  const path = `${school}/${chat}/${message}.${file.ext}`;
  must(await db.storage.from(BUCKET).upload(path, bytes, { contentType: String(about.mime_type).split(";")[0].trim(), upsert: true }));
  must(await db.from("wa_messages").update({ file: { name: file.name, path } }).eq("id", message));
}

async function incoming(payload: unknown) {
  const got = read(payload) as unknown as { messages: Row[]; states: Row[]; templates: Row[] };
  for (const m of got.messages) {
    const stop = saysStop(m.body) ? true : saysStart(m.body) ? false : null;
    const waits = wantsAnswer(m as { kind: string; body: string });
    const r = must(await db.rpc("wa_in", { p_number: m.number, p_phone: m.phone, p_user: m.user, p_name: m.name, p_wamid: m.id, p_kind: m.kind, p_body: m.body, p_at: m.at, p_waits: waits, p_stop: stop })) as Row | null;
    if (!r) continue;
    if (m.media) later(keep(r.school, r.chat, r.message, m.number, m.kind, m.media));
    if (r.waits) later(prepare(r.chat, r.message));
  }
  for (const s of got.states) must(await db.rpc("wa_status", { p_id: null, p_wamid: s.id, p_state: s.state, p_problem: s.problem }));
  for (const t of got.templates) {
    const job = jobOf(t.name);
    if (job) must(await db.from("wa_template_states").update({ state: templateState(t.event, ""), problem: t.problem || null, at: new Date().toISOString() }).eq("account", t.account).eq("job", job.job).eq("version", job.version));
  }
}

// ------------------------------------------------------------- what goes out

async function send() {
  const until = Date.now() + 100_000;
  let sent = 0;
  const fine = new Set<string>();
  while (Date.now() < until) {
    const list = must(await db.rpc("wa_take", { p_many: 20 })) as Row[];
    if (!list.length) break;
    await Promise.all(list.map(async (m) => {
      const said = (state: string, wamid: string | null, why: string | null) => db.rpc("wa_status", { p_id: m.id, p_wamid: wamid, p_state: state, p_problem: why }).then(must);
      try {
        const link = m.file ? must(await db.storage.from(BUCKET).createSignedUrl(m.file.path, 3600)).signedUrl : null;
        const r = await meta(`${m.number_id}/messages`, sendBody(m, link));
        await said("sent", r.messages?.[0]?.id ?? null, null);
        sent++;
        fine.add(m.number_id);
      } catch (err) {
        if (!(err instanceof MetaError)) {
          // No answer from Meta: it may have gone, so it isn't sent again
          console.log(`send ${String(err).slice(0, 200)}`);
          return said("failed", null, "We couldn’t tell if this was sent");
        }
        console.log(`send ${err.code} ${err.message}`);
        if (ours(err.code)) must(await db.from("wa_numbers").update({ problem: `${err.code}: ${err.message}` }).eq("id", m.number_id));
        if (again(err.code) && m.tries < 5) must(await db.from("wa_messages").update({ state: "queued", after: new Date(Date.now() + m.tries * 3 * 60_000).toISOString() }).eq("id", m.id).eq("state", "sending"));
        else await said("failed", null, problem(err.code));
      }
    }));
  }
  if (fine.size) must(await db.from("wa_numbers").update({ problem: null }).in("id", [...fine]).not("problem", "is", null));
  return sent;
}

// ------------------------------------------------------------- numbers

// The reminders at WhatsApp: those it hasn't seen are sent for approval
async function templates(account: string) {
  const mine = must(await db.from("wa_templates").select("job, version, body")) as Row[];
  const there = new Map<string, Row>();
  let after = "";
  for (let page = 0; page < 5; page++) {
    const got = await meta(`${account}/message_templates?fields=name,status,category,rejected_reason&limit=100${after}`);
    for (const t of got.data ?? []) there.set(t.name, t);
    if (!got.paging?.next) break;
    after = `&after=${encodeURIComponent(got.paging.cursors.after)}`;
  }
  for (const t of mine) {
    let state = "refused", why: string | null = null;
    try {
      const known = there.get(templateName(t.job, t.version)) ?? await meta(`${account}/message_templates`, templateAsk(t as never));
      state = templateState(known.status, known.category);
      why = state !== "refused" ? null : known.category === "MARKETING" ? "WhatsApp calls it advertising" : known.rejected_reason ?? known.status ?? null;
    } catch (err) {
      why = String((err as Error).message).slice(0, 200);
    }
    must(await db.from("wa_template_states").upsert({ account, job: t.job, version: t.version, state, problem: why, at: new Date().toISOString() }));
  }
}

async function connect(id: string) {
  const n = must(await db.from("wa_numbers").select("id, account, pin").eq("id", id).single()) as Row;
  try {
    const { data } = await meta(`${n.account}/phone_numbers?fields=id,display_phone_number,status,platform_type&limit=100`);
    const it = (data ?? []).find((x: Row) => x.id === id);
    if (!it) throw new Error("This number isn’t in that WhatsApp account");
    await meta(`${n.account}/subscribed_apps`, {});
    if (it.status !== "CONNECTED" || it.platform_type !== "CLOUD_API") {
      await meta(`${id}/register`, { messaging_product: "whatsapp", pin: n.pin }).catch((err) => {
        throw err.code === 133005 ? new Error("The number has its own PIN. Turn off two-step verification for it in WhatsApp Manager, then try again") : err;
      });
    }
    must(await db.from("wa_numbers").update({ state: "on", problem: null, number: it.display_phone_number }).eq("id", id));
  } catch (err) {
    must(await db.from("wa_numbers").update({ state: "error", problem: String((err as Error).message).slice(0, 300) }).eq("id", id));
    return;
  }
  await templates(n.account);
}

async function clean() {
  const old = must(await db.from("wa_chats").select("id").lt("last_at", new Date(Date.now() - 365 * 864e5).toISOString()).limit(200)) as Row[];
  const ids = old.map((c) => c.id);
  for (let i = 0; i < ids.length; i += 50) {
    const some = ids.slice(i, i + 50);
    const files = must(await db.from("wa_messages").select("file").in("chat_id", some).not("file", "is", null).limit(1000)) as Row[];
    for (let j = 0; j < files.length; j += 100) must(await db.storage.from(BUCKET).remove(files.slice(j, j + 100).map((f) => f.file.path)));
    if (files.length < 1000) must(await db.from("wa_chats").delete().in("id", some));
  }
  const strays = must(await db.rpc("wa_strays")) as string[];
  if (strays.length) must(await db.storage.from(BUCKET).remove(strays));
  const on = must(await db.from("wa_numbers").select("account").eq("state", "on")) as Row[];
  for (const account of new Set(on.map((n) => n.account as string))) await templates(account).catch((err) => console.log(`templates ${String(err).slice(0, 200)}`));
  return ids.length;
}

Deno.serve(async (req) => {
  if (req.method === "GET") {
    const q = new URL(req.url).searchParams;
    if (q.get("hub.mode") !== "subscribe" || !same(q.get("hub.verify_token"), Deno.env.get("WHATSAPP_VERIFY_TOKEN"))) return reply({ error: "token" }, 403);
    return new Response((q.get("hub.challenge") ?? "").slice(0, 200), { headers: { "Content-Type": "text/plain" } });
  }
  if (req.method !== "POST") return reply({ error: "method" }, 405);

  if (same(req.headers.get("x-push-secret"), Deno.env.get("PUSH_SECRET"))) {
    const job = await req.json().catch(() => ({}));
    if (job.send) later(send());
    if (typeof job.draft === "string") later(prepare(job.draft, null, true));
    if (typeof job.connect === "string") later(connect(job.connect));
    if (job.clean) later(clean());
    return reply({ ok: true });
  }

  const raw = new Uint8Array(await req.arrayBuffer());
  if (raw.byteLength > 5_000_000 || !(await signedBy(raw, req.headers.get("x-hub-signature-256"), Deno.env.get("WHATSAPP_APP_SECRET")))) return reply({ error: "signature" }, 401);
  // Anything but 200 and Meta sends it again; what was kept isn't kept twice
  await incoming(JSON.parse(new TextDecoder().decode(raw)));
  return reply({ ok: true });
});
