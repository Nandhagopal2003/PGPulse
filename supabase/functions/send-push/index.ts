import { createClient } from "npm:@supabase/supabase-js@2";
import { handle, type Store } from "./handler.ts";

const secretKeys = Deno.env.get("SUPABASE_SECRET_KEYS");
const adminKey = secretKeys
  ? JSON.parse(secretKeys).default
  : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const db = createClient(Deno.env.get("SUPABASE_URL")!, adminKey!, {
  auth: { persistSession: false },
});

const store: Store = {
  async notification(id) {
    const { data, error } = await db.from("notifications")
      .select("id, user_id, type, title, body, data").eq("id", id).maybeSingle();
    if (error) throw error;
    return data;
  },
  async deviceTokens(userId) {
    const { data, error } = await db.from("device_tokens").select("token").eq("user_id", userId);
    if (error) throw error;
    return data.map((row) => row.token);
  },
  async removeDeviceTokens(tokens) {
    const { error } = await db.from("device_tokens").delete().in("token", tokens);
    if (error) throw error;
  },
};

Deno.serve((request) =>
  handle(request, {
    secret: Deno.env.get("PUSH_SECRET"),
    serviceAccount: Deno.env.get("FIREBASE_SERVICE_ACCOUNT"),
  }, store)
);
