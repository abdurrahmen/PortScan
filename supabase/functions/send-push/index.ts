import { serve } from 'https://deno.land/std@0.190.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { create, getNumericDate } from 'https://deno.land/x/djwt@v3.0.2/mod.ts'

// Required Supabase secrets:
//   FIREBASE_SERVICE_ACCOUNT_JSON  (full service account key JSON as a string)
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY (automatically available)

async function getAccessToken(serviceAccount: Record<string, string>): Promise<string> {
  const now = Math.floor(Date.now() / 1000)

  // Import the RS256 private key from PEM
  const privateKeyPem = serviceAccount.private_key
  const pemBody = privateKeyPem
    .replace(/-----BEGIN PRIVATE KEY-----/, '')
    .replace(/-----END PRIVATE KEY-----/, '')
    .replace(/\s/g, '')
  const keyBytes = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0))
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    keyBytes,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  )

  const jwt = await create(
    { alg: 'RS256', typ: 'JWT' },
    {
      iss: serviceAccount.client_email,
      sub: serviceAccount.client_email,
      aud: 'https://oauth2.googleapis.com/token',
      iat: getNumericDate(0),
      exp: getNumericDate(60 * 60),
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
    },
    cryptoKey,
  )

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  })

  if (!tokenRes.ok) {
    const errText = await tokenRes.text()
    throw new Error(`Failed to get OAuth2 token: ${errText}`)
  }

  const { access_token } = await tokenRes.json()
  return access_token as string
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
