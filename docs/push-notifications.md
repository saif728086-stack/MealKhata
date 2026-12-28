# Push notifications (FCM)

Client ready: firebase_core + firebase_messaging +
flutter_local_notifications, package com.rayhan.miladda,
project mil-adda, permission request, foreground/background
display, token saved to profiles.fcm_token (migration 00013).

## Server sending — exact next step (Rayhan)
Sending needs a Firebase service-account key. NEVER paste it
in chat. Steps:
1. Firebase console -> Project settings (gear) ->
   Service accounts -> Generate new private key.
2. Upload the downloaded JSON file here as a file attachment
   (not pasted text), or set it yourself as a Supabase secret:
   Supabase dashboard -> Edge Functions -> Secrets ->
   name FIREBASE_SERVICE_ACCOUNT, value = whole JSON.
3. Deploy supabase/functions/send-push (needs Supabase CLI or
   dashboard function editor; Muse can do it once secret set).
4. Call it from app/DB when a notifications row is inserted
   (Database Webhook on public.notifications -> send-push).

Until then in-app notification feed works; phone shade push
will not arrive because nothing sends yet.
