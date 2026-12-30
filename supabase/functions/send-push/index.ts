// Supabase Edge Function: send FCM push for one
// mess_notifications row (Database Webhook on INSERT).
//
// Recipients:
//   row.user_id set  -> that member only
//   row.user_id null -> every active member of row.mess_id,
//                       except row.actor_id (the person who
//                       added the entry does not need a push)
// Tokens come from profiles.fcm_token (live since migration
// 00013). Requires secret FIREBASE_SERVICE_ACCOUNT (Firebase
// service-account JSON; never commit it). Optional secret
// WEBHOOK_SECRET: when set, the webhook must send it as the
// x-webhook-secret header. Deploy steps:
// docs/push-notifications.md
import { createClient } from "jsr:@supabase/supabase-js@2";

const TITLES: Record<string, string> = {
  meal: "🍔🍛 মিল যুক্ত করা হয়েছে",
  deposit: "💰 টাকা জমা করা হয়েছে",
  bazar: "🛒 বাজার খরচ যুক্ত করা হয়েছে",
  expense: "🧾 অন্যান্য খরচ যুক্ত করা হয়েছে",
  join_request: "🙋 যোগ দেওয়ার অনুরোধ",
  join_approved: "🎉 যোগ দেওয়া অনুমোদিত হয়েছে",
  meal_request: "🍽️ মিল রিকুয়েস্ট",
  meal_request_decided: "🍽️ মিল রিকুয়েস্টের সিদ্ধান্ত হয়েছে",
  bazar_duty: "🛒 বাজার ডিউটি দেওয়া হয়েছে",
  permission: "⭐ বিশেষ অনুমতি",
  month_closed: "📋 মাস বন্ধ হয়েছে",
  month_started: "🌅 নতুন মাস শুরু হয়েছে",
  notice: "📢 নোটিশ",
  chat_message: "💬 মেস চ্যাট",
};

const ISO_DATE = /^\d{4}-\d{2}-\d{2}([T ].*)?$/;
const AMOUNT_ONLY = /^[৳$]?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?$/;

function isBadText(value: string): boolean {
  return value === "" || ISO_DATE.test(value) || AMOUNT_ONLY.test(value);
}

// Legacy rows carry a raw date/amount as title/body; never
// push that to a phone shade. Mirrors the app-side mapping in
// lib/features/accounts/domain/notification_display.dart.
function displayText(row: any): { kind: string; title: string; body: string } {
  const kind = TITLES[row.kind] && row.kind !== "notice"
    ? row.kind
    : TITLES[row.type] && row.type !== "notice"
    ? row.type
    : row.kind ?? row.type ?? "notice";
  const rawTitle = String(row.title ?? "").trim();
  const rawBody = String(row.body ?? row.message ?? "").trim();
  const amountMatch = [rawTitle, rawBody]
    .find((v) => AMOUNT_ONLY.test(v))
    ?.replace(/[^0-9.]/g, "");
  const amount = amountMatch
    ? String(parseFloat(amountMatch)).replace(/\.0+$/, "")
    : null;
  const EMOJI: Record<string, string> = {
    meal: "🍔🍛",
    deposit: "💰",
    bazar: "🛒",
    bazar_duty: "🛒",
    expense: "🧾",
    notice: "📢",
    join_request: "🙋",
    join_approved: "🎉",
    meal_request: "🍽️",
    meal_request_decided: rawTitle.includes("বাতিল") ? "❌" : "✅",
    permission: "⭐",
    month_closed: "📋",
    month_started: "🌅",
    chat_message: "💬",
  };
  const baseTitle = isBadText(rawTitle)
    ? TITLES[kind] ?? "🧾 হিসাব যোগ হয়েছে"
    : rawTitle;
  const title = /^[^\u0000-\u2fff]/u.test(baseTitle)
    ? baseTitle
    : `${EMOJI[kind] ?? "🔔"} ${baseTitle}`;
  let body = rawBody;
  if (isBadText(rawBody)) {
    body = kind === "meal" && amount
      ? `আপনার নামে ${amount} মিল যুক্ত করা হয়েছে।`
      : amount
      ? `${amount} টাকার হিসাব যোগ হয়েছে।`
      : title;
    if (kind === "deposit" && amount) {
      body = `আপনার নামে ${amount} টাকা জমা করা হয়েছে।`;
    } else if (kind === "bazar" && amount) {
      body = `আপনার বাজারে ${amount} টাকা খরচ যুক্ত করা হয়েছে।`;
    } else if (kind === "expense" && amount) {
      body = `আপনার নামে ${amount} টাকা অন্যান্য খরচ যুক্ত করা হয়েছে।`;
    }
  }
  // FCM payloads are small; a huge notice body must not
  // kill the push. Full text stays in the app notice board.
  if (body.length > 240) body = body.slice(0, 237) + "…";
  return { kind, title, body };
}

async function accessToken(sa: any): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const enc = (o: unknown) =>
    btoa(JSON.stringify(o)).replaceAll("+", "-").replaceAll("/", "_")
      .replaceAll("=", "");
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${
    enc({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })
  }`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "")
    .replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${
    btoa(String.fromCharCode(...new Uint8Array(sig)))
      .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "")
  }`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  const json = await res.json();
  if (!json.access_token) {
    throw new Error(
      `oauth token failed: ${res.status} ${json.error ?? "unknown"}`,
    );
  }
  return json.access_token;
}

Deno.serve(async (req) => {
  const webhookSecret = Deno.env.get("WEBHOOK_SECRET");
  if (
    webhookSecret &&
    req.headers.get("x-webhook-secret") !== webhookSecret
  ) {
    return Response.json({ error: "unauthorized" }, { status: 401 });
  }

  const sa = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}");
  if (!sa.project_id || !sa.private_key || !sa.client_email) {
    return Response.json({ error: "secret not set" }, { status: 500 });
  }

  const payload = await req.json().catch(() => null);
  // Database Webhook shape: { type: "INSERT", table, record }.
  // A bare record (manual test call) is also accepted.
  if (payload?.type && payload.type !== "INSERT") {
    return Response.json({ skipped: `not an insert: ${payload.type}` });
  }
  const row = payload?.record ?? payload;
  if (!row || (!row.user_id && !row.mess_id)) {
    return Response.json({ error: "no record" }, { status: 400 });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // A row addressed to its own actor is never pushed: your
  // own chat message must not notify yourself, even if a
  // trigger version inserts a row for the sender too.
  if (row.user_id && row.actor_id && row.user_id === row.actor_id) {
    return Response.json({ skipped: "own row" });
  }

  // Resolve recipient user ids.
  let recipientIds: string[] = [];
  if (row.user_id) {
    recipientIds = [row.user_id];
  } else {
    const { data: members, error } = await supabase
      .from("mess_members")
      .select("user_id")
      .eq("mess_id", row.mess_id)
      .eq("status", "active");
    if (error) {
      return Response.json({ error: error.message }, { status: 500 });
    }
    recipientIds = (members ?? [])
      .map((m: any) => m.user_id)
      .filter((id: string) => id && id !== row.actor_id);
  }
  if (recipientIds.length === 0) {
    return Response.json({ skipped: "no recipients" });
  }

  const { data: profiles, error: profileError } = await supabase
    .from("profiles")
    .select("id, fcm_token, chat_notifications_muted")
    .in("id", recipientIds)
    .not("fcm_token", "is", null);
  if (profileError) {
    return Response.json({ error: profileError.message }, { status: 500 });
  }
  const isChat = (row.kind ?? row.type) === "chat_message";
  const targets = (profiles ?? []).filter(
    (p: any) =>
      typeof p.fcm_token === "string" && p.fcm_token.trim() !== "" &&
      !(isChat && p.chat_notifications_muted === true),
  );
  // One push per device token, even if two profiles share it.
  const seen = new Set<string>();
  const uniqueTargets = targets.filter((p: any) => {
    if (seen.has(p.fcm_token)) return false;
    seen.add(p.fcm_token);
    return true;
  });
  if (uniqueTargets.length === 0) {
    return Response.json({
      skipped: "no tokens",
      recipients: recipientIds.length,
    });
  }

  const { kind, title, body } = displayText(row);
  const token = await accessToken(sa);
  const results = [];
  for (const target of uniqueTargets) {
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: target.fcm_token,
            notification: { title, body },
            data: {
              kind: String(kind),
              title,
              body,
              mess_id: String(row.mess_id ?? ""),
              notification_id: String(row.id ?? ""),
            },
            android: {
              priority: "high",
              notification: { channel_id: "mil_adda_default" },
            },
          },
        }),
      },
    );
    const text = await res.text();
    // Dead token (app uninstalled / token rotated): clear it
    // so later sends skip this device.
    if (res.status === 404 || text.includes("UNREGISTERED")) {
      await supabase.from("profiles")
        .update({ fcm_token: null })
        .eq("id", target.id)
        .eq("fcm_token", target.fcm_token);
    }
    results.push({ user_id: target.id, status: res.status });
  }
  return Response.json({ sent: results.length, results });
});
