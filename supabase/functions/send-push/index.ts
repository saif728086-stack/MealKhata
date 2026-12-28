// Supabase Edge Function: send FCM push for a notification row.
// Requires secret FIREBASE_SERVICE_ACCOUNT (service-account JSON
// from Firebase console). Never commit that key.
// Deploy: supabase functions deploy send-push
// Trigger: Database Webhook on INSERT into public.notifications.
import { createClient } from "jsr:@supabase/supabase-js@2";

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
  return (await res.json()).access_token;
}

Deno.serve(async (req) => {
  const sa = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}");
  if (!sa.project_id) {
    return Response.json({ error: "secret not set" }, { status: 500 });
  }
  const payload = await req.json();
  const row = payload.record ?? payload;
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
  const { data: profile } = await supabase.from("profiles")
    .select("fcm_token").eq("id", row.user_id).single();
  if (!profile?.fcm_token) return Response.json({ skipped: "no token" });
  const token = await accessToken(sa);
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
          token: profile.fcm_token,
          notification: {
            title: row.title ?? "মিল আড্ডা",
            body: row.body ?? row.message ?? "",
          },
          android: {
            notification: { channel_id: "mil_adda_default" },
          },
        },
      }),
    },
  );
  return Response.json({ status: res.status, body: await res.text() });
});
