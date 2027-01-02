// Notifications for a new message or notice: the app calls this right
// after sending one ({ message }, { notice } or { batch }, a bulk message).
// message_push(), notice_push() or bulk_push() in the database decides who
// hears about it (once, only while it is new), and each of their devices
// gets a push: Web Push for a browser/PWA, FCM for the Android/iOS app
// (its "endpoint" column holds the FCM registration token instead of a
// push-service URL — see the native_push migration).
// A cancelled payment ({ cancel }: its payment-log row) comes from a trigger
// in the database; cancel_push() tells each owner (see its migration).
// So does a request to join ({ access }: its id); access_push() tells owners.
// And the AI staff's: an approved note to staff ({ nudge }: its
// ai_employee_log id; nudge_push()), and a hire asked for, started or ended
// ({ hire }: its ai_staff id; hire_push() tells Godview or the owners).
// And WhatsApp's: someone waits for an answer ({ chat }: its wa_chats id;
// wa_push() tells the owner and admins, once).
// The everyday ones ({ slot }: attendance reminders, morning to-do…) come
// from pg_cron; daily_push() decides those (see its migration).
// Who may ask: the daily slots, cancels, join requests and reminders carry the database's secret
// (x-push-secret, the PUSH_SECRET secret, kept in Vault as push_secret);
// the rest need a signed-in person, not just the public key.
// Devices the push service says are gone are forgotten. Deploy with:
//   npx supabase functions deploy push-message
// Needs the VAPID_PUBLIC_KEY and VAPID_PRIVATE_KEY secrets (the public key
// is also in frontend/src/pwa/push.js), and FCM_SERVICE_ACCOUNT (the
// Firebase service account JSON, as one line) for the native app.
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import { createClient } from "jsr:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";
import { GoogleAuth } from "npm:google-auth-library@9";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

webpush.setVapidDetails("https://godview.in", Deno.env.get("VAPID_PUBLIC_KEY")!, Deno.env.get("VAPID_PRIVATE_KEY")!);

// Firebase Cloud Messaging: one access token per invocation (a cold start
// per request, so caching across calls isn't worth it), reused for every
// native device this invocation sends to.
const fcmAuth = (() => {
  const json = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!json) return null;
  // A malformed secret used to throw here, at start-up, so every call
  // failed and browser notifications stopped too (13 to 19 Nov 2026). Now
  // only the Android/iOS sends are skipped, and the log says why.
  try {
    const credentials = JSON.parse(json);
    if (!credentials?.project_id || !credentials?.private_key) throw new Error("missing project_id or private_key");
    return { projectId: credentials.project_id as string, auth: new GoogleAuth({ credentials, scopes: ["https://www.googleapis.com/auth/firebase.messaging"] }) };
  } catch (err) {
    console.error(`FCM_SERVICE_ACCOUNT is not a valid service account JSON (${err instanceof Error ? err.message : err}); native pushes are off`);
    return null;
  }
})();

async function sendFcm(token: string, title: string, body: string, url: string) {
  if (!fcmAuth) throw new Error("FCM not configured");
  const client = await fcmAuth.auth.getClient();
  const { token: accessToken } = await client.getAccessToken();
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${fcmAuth.projectId}/messages:send`, {
    method: "POST",
    headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
    body: JSON.stringify({ message: { token, notification: { title, body }, data: { url } } }),
  });
  if (!res.ok) {
    const text = await res.text();
    const unregistered = text.includes("UNREGISTERED") || text.includes("NOT_FOUND") || text.includes("INVALID_ARGUMENT");
    throw Object.assign(new Error(text.slice(0, 200)), { unregistered });
  }
}

// The secret, compared in constant time. An unset secret matches nothing.
function same(given: string, secret: string) {
  if (!secret || given.length !== secret.length) return false;
  let diff = 0;
  for (let i = 0; i < secret.length; i++) diff |= given.charCodeAt(i) ^ secret.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ sent: 0 }, 405);

  const { message, notice, batch, slot, cancel, access, nudge, hire, chat } = await req.json().catch(() => ({}));
  const id = message ?? notice ?? batch ?? access ?? nudge ?? hire ?? chat;
  const daily = typeof slot === "string" && /^[a-z-]{2,30}$/.test(slot);
  const cancelled = Number.isSafeInteger(cancel) && cancel > 0;
  if (!daily && !cancelled && (typeof id !== "string" || !/^[0-9a-f-]{36}$/.test(id))) return reply({ sent: 0 }, 400);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  // The database itself; a bulk message too, when an automation sent it
  const ours = same(req.headers.get("x-push-secret") ?? "", Deno.env.get("PUSH_SECRET") ?? "");
  if (daily || cancelled || access || nudge || hire || chat) {
    if (!ours) return reply({ sent: 0 }, 401);
  } else if (!(batch && ours)) {
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: who } = await admin.auth.getUser(jwt);
    if (!who?.user) return reply({ sent: 0 }, 401);
  }
  const { data: rows, error } = daily
    ? await admin.rpc("daily_push", { p_slot: slot })
    : cancelled
    ? await admin.rpc("cancel_push", { p_log: cancel })
    : access
    ? await admin.rpc("access_push", { p_request: id })
    : nudge
    ? await admin.rpc("nudge_push", { p_log: id })
    : hire
    ? await admin.rpc("hire_push", { p_hire: id })
    : chat
    ? await admin.rpc("wa_push", { p_chat: id })
    : message
    ? await admin.rpc("message_push", { p_message: id })
    : batch
    ? await admin.rpc("bulk_push", { p_batch: id })
    : await admin.rpc("notice_push", { p_notice: id });
  if (error) return reply({ sent: 0 }, 500);

  let sent = 0;
  const send = async (r: Record<string, string>) => {
    const t0 = Date.now();
    if (r.platform !== "web") {
      // FCM: the "endpoint" column holds the registration token, not a URL.
      try {
        await sendFcm(r.sub_endpoint, r.title, r.body, r.url);
        console.log(`push fcm-${r.platform} ok ${Date.now() - t0}ms`);
        sent++;
      } catch (e) {
        const err = e as { unregistered?: boolean; message?: string };
        console.log(`push fcm-${r.platform} failed ${Date.now() - t0}ms ${String(err.message ?? e).slice(0, 200)}`);
        if (err.unregistered) await admin.rpc("forget_push_subscription", { p_endpoint: r.sub_endpoint });
      }
      return;
    }
    // Logged (push service, its answer, time taken) to tell our delays
    // from the push service's: Logs in the dashboard's function page.
    const host = new URL(r.sub_endpoint).host;
    try {
      const res = await webpush.sendNotification(
        { endpoint: r.sub_endpoint, keys: { p256dh: r.sub_p256dh, auth: r.sub_auth } },
        JSON.stringify({ title: r.title, body: r.body, url: r.url }),
        { TTL: 24 * 60 * 60, urgency: "high" }
      );
      console.log(`push ${host} ${res.statusCode} ${Date.now() - t0}ms`);
      sent++;
    } catch (e) {
      const { statusCode: status, body } = e as { statusCode?: number; body?: string };
      console.log(`push ${host} failed ${status ?? "?"} ${Date.now() - t0}ms ${String(body ?? e).slice(0, 200)}`);
      if (status === 404 || status === 410) await admin.rpc("forget_push_subscription", { p_endpoint: r.sub_endpoint });
    }
  };
  // A notice (or an everyday one) can go to a whole school: 50 devices at a time.
  const all = (rows ?? []) as Record<string, string>[];
  for (let i = 0; i < all.length; i += 50) await Promise.all(all.slice(i, i + 50).map(send));
  return reply({ sent });
});
