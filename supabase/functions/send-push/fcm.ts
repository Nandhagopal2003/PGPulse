// Talks to Firebase Cloud Messaging (HTTP v1).

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

export interface PushMessage {
  title: string;
  body: string;
  data: Record<string, string>;
}

export type SendResult = "sent" | "gone" | "failed";

const base64Url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

let cached: { token: string; expiresAt: number; account: string } | null = null;

export async function accessToken(account: ServiceAccount, now = Date.now()): Promise<string> {
  if (cached && cached.account === account.client_email && cached.expiresAt > now + 60_000) {
    return cached.token;
  }
  const encode = (value: unknown) => base64Url(new TextEncoder().encode(JSON.stringify(value)));
  const issued = Math.floor(now / 1000);
  const unsigned = `${encode({ alg: "RS256", typ: "JWT" })}.${
    encode({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: issued,
      exp: issued + 3600,
    })
  }`;
  const pem = account.private_key.replace(/-----[^-]+-----|\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64Url(new Uint8Array(signature))}`,
    }),
  });
  if (!response.ok) throw new Error(`Google sign-in failed (${response.status})`);
  const json = await response.json();
  cached = {
    token: json.access_token,
    expiresAt: now + json.expires_in * 1000,
    account: account.client_email,
  };
  return cached.token;
}

export async function send(
  account: ServiceAccount,
  token: string,
  deviceToken: string,
  message: PushMessage,
): Promise<SendResult> {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        message: {
          token: deviceToken,
          notification: { title: message.title, body: message.body },
          data: message.data,
          android: { priority: "HIGH" },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    },
  );
  if (response.ok) return "sent";
  const error = await response.text();
  // The app was removed from that phone, so its address is no longer valid.
  if (response.status === 404 || error.includes("UNREGISTERED")) return "gone";
  console.error(`FCM ${response.status}: ${error.slice(0, 300)}`);
  return "failed";
}
