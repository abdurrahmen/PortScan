import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { JWT } from "https://esm.sh/google-auth-library@9"

serve(async (req) => {
  const payload = await req.json()
  const record = payload.record // The new notification row inserted

  // 1. Initialize Supabase Client
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
  )

  // 2. Query target device tokens for the specific company/member
  let query = supabase
    .from("member_devices")
    .select("token")
    .eq("company_id", record.company_id)

  if (record.recipient_member_id) {
    query = query.eq("member_id", record.recipient_member_id)
  }

  const { data: devices } = await query
  if (!devices?.length) return new Response("No registered devices found.", { status: 200 })

  // 3. Authenticate with Firebase using the Service Account
  const serviceAccount = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT")!)
  const client = new JWT({
    email: serviceAccount.client_email,
    key: serviceAccount.private_key,
    scopes: ['https://www.googleapis.com/auth/cloud-platform'],
  })
  
  const tokenCredentials = await client.getAccessToken()
  const accessToken = tokenCredentials.token

  // 4. Send the notification to each device token via FCM HTTP v1 API
  const projectId = serviceAccount.project_id
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`

  for (const device of devices) {
    await fetch(fcmUrl, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token: device.token,
          notification: {
            title: record.title,
            body: record.body,
          },
          data: record.data || {},
        }
      }),
    })
  }

  return new Response("Notifications processed successfully", { status: 200 })
})
