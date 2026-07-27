import { serve } from 'https://deno.land/std@0.190.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

// Required Supabase secrets:
//   FIREBASE_SERVICE_ACCOUNT_JSON  (full service account key JSON as a string)
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY (automatically available)

async function getAccessToken(serviceAccount: {
  client_email: string;
  private_key: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: 'RS256', typ: 'JWT' };
  const claims = {
    iss: serviceAccount.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    exp: now + 3600,
    iat: now,
  };

  const encoder = new TextEncoder();
  const base64url = (input: Uint8Array | string) => {
    const bytes = typeof input === 'string' ? encoder.encode(input) : input;
    return btoa(String.fromCharCode(...bytes))
      .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  };

  const headerB64 = base64url(JSON.stringify(header));
  const claimsB64 = base64url(JSON.stringify(claims));
  const unsigned = `${headerB64}.${claimsB64}`;

  const pemContents = serviceAccount.private_key
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s/g, '');
  const binaryDer = Uint8Array.from(atob(pemContents), c => c.charCodeAt(0));

  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    binaryDer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    encoder.encode(unsigned),
  );

  const signatureB64 = base64url(new Uint8Array(signature));
  const jwt = `${unsigned}.${signatureB64}`;

  const tokenResponse = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenResponse.ok) {
    const errText = await tokenResponse.text();
    throw new Error(`Token exchange failed: ${tokenResponse.status} ${errText}`);
  }

  const tokenData = await tokenResponse.json();
  return tokenData.access_token;
}


serve(async (req) => {
  try {
    const { member_id, title, body, data } = await req.json()

    if (!member_id || !title || !body) {
      return new Response(JSON.stringify({ error: 'member_id, title and body are required' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      })
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    )

    const { data: devices, error: devErr } = await supabase
      .from('member_devices')
      .select('fcm_token')
      .eq('member_id', member_id)

    if (devErr) {
      console.error('[send-push] Error querying devices:', devErr)
      return new Response(JSON.stringify({ error: devErr.message }), { status: 500 })
    }

    if (!devices || devices.length === 0) {
      return new Response(JSON.stringify({ sent: 0, reason: 'no devices registered' }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    }

    const serviceAccount = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')!)
    const accessToken = await getAccessToken(serviceAccount)
    const projectId = serviceAccount.project_id

    let sent = 0
    const failed: string[] = []

    for (const device of devices) {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token: device.fcm_token,
              notification: { title, body },
              data: data ?? {},
            },
          }),
        },
      )
      if (res.ok) {
        sent++
      } else {
        const errText = await res.text()
        console.error(`[send-push] FCM error for token ${device.fcm_token.substring(0, 10)}...: ${errText}`)
        failed.push(device.fcm_token.substring(0, 10))
      }
    }

    return new Response(JSON.stringify({ sent, failed: failed.length }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  } catch (e) {
    console.error('[send-push] Unexpected error:', e)
    return new Response(JSON.stringify({ error: String(e) }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    })
  }
})
