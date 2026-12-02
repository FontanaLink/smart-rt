// Supabase Edge Function: Trigger FCM Push Notification when RT data changes
// Deploy: supabase functions deploy notify-rt-update
// Env secrets needed: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY,
//                     FCM_PROJECT_ID, FCM_SERVER_ACCESS_TOKEN

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface NotifyPayload {
  rt_id: string;
  title: string;
  body: string;
  route?: string;
  target_user_id?: string | null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), { status: 405 });
  }

  // 1. Verify JWT (Authorization header) and user role/rt_id ownership
  const authHeader = req.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return new Response(JSON.stringify({ error: 'Missing or invalid Authorization header' }), {
      status: 401,
    });
  }
  const jwt = authHeader.split(' ')[1];

  const supabaseAnon = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { global: { headers: { Authorization: `Bearer ${jwt}` } } }
  );

  // Get authenticated user
  const { data: { user }, error: userError } = await supabaseAnon.auth.getUser(jwt);
  if (userError || !user) {
    return new Response(JSON.stringify({ error: 'Invalid token' }), { status: 401 });
  }

  // Fetch user profile to check role and rt_id
  const { data: profile, error: profileError } = await supabaseAnon
    .from('profiles')
    .select('role, rt_id')
    .eq('id', user.id)
    .maybeSingle();

  if (profileError || !profile) {
    return new Response(JSON.stringify({ error: 'Profile not found' }), { status: 401 });
  }

  // Role must be pengurus (sekretaris, bendahara, ketua_rt, super_admin)
  const allowedRoles = ['sekretaris', 'bendahara', 'ketua_rt', 'super_admin'];
  if (!allowedRoles.includes(profile.role)) {
    return new Response(JSON.stringify({ error: 'Forbidden: insufficient role' }), { status: 403 });
  }

  // Parse request payload after auth to avoid unnecessary work
  let payload: NotifyPayload;
  try {
    payload = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), { status: 400 });
  }

  if (!payload.rt_id || !payload.title || !payload.body) {
    return new Response(JSON.stringify({ error: 'rt_id, title, and body are required' }), { status: 400 });
  }

  // Check rt_id ownership: pengurus can only send notifications to their own RT
  if (profile.rt_id !== payload.rt_id) {
    return new Response(JSON.stringify({ error: 'Forbidden: rt_id mismatch' }), { status: 403 });
  }

  // 2. Use service role client for fetching device tokens and sending FCM (bypasses RLS)
  const supabaseService = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  );

  let query = supabaseService
    .from('device_tokens')
    .select('fcm_token')
    .eq('rt_id', payload.rt_id);
  if (payload.target_user_id) {
    query = query.eq('user_id', payload.target_user_id);
  }

  const { data: rows, error: tokensError } = await query;
  if (tokensError) throw tokensError;

  const tokens = (rows ?? []).map((r: { fcm_token: string }) => r.fcm_token).filter(Boolean);
  const fcmProjectId = Deno.env.get('FCM_PROJECT_ID') ?? '';
  const fcmAccessToken = Deno.env.get('FCM_SERVER_ACCESS_TOKEN') ?? '';

  if (!fcmProjectId || !fcmAccessToken || tokens.length === 0) {
    return new Response(
      JSON.stringify({ ok: true, sent: 0, note: 'No FCM credentials or registered device tokens yet' }),
      { headers: { 'Content-Type': 'application/json' } }
    );
  }

  let sent = 0;
  for (const token of tokens) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${fcmProjectId}/messages:send`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${fcmAccessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: payload.title, body: payload.body },
          data: { rt_id: payload.rt_id, route: payload.route ?? '/' },
        },
      }),
    });
    if (res.ok) sent += 1;
  }

  return new Response(JSON.stringify({ ok: true, totalTokens: tokens.length, sent }), {
    headers: { 'Content-Type': 'application/json' },
  });
});