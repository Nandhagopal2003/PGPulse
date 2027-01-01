import { accessToken, send, type ServiceAccount } from "./fcm.ts";

export interface Notification {
  id: string;
  user_id: string;
  type: string;
  title: string;
  body: string;
  data: Record<string, unknown>;
}

export interface Store {
  notification(id: string): Promise<Notification | null>;
  deviceTokens(userId: string): Promise<string[]>;
  removeDeviceTokens(tokens: string[]): Promise<void>;
}

export interface Config {
  secret: string | undefined;
  serviceAccount: string | undefined;
}

const reply = (status: number, body: unknown) => Response.json(body, { status });

async function sameSecret(given: string, expected: string): Promise<boolean> {
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  const [a, b] = await Promise.all([digest(given), digest(expected)]);
  return a.reduce((difference, byte, index) => difference | (byte ^ b[index]), 0) === 0;
}

// Only the database calls this, using the secret it shares with this function.
// It sends an id, never the text, so a caller cannot invent a message.
export async function handle(request: Request, config: Config, store: Store): Promise<Response> {
  if (request.method !== "POST") return reply(405, { error: "POST only" });
  if (!config.secret || !config.serviceAccount) return reply(503, { error: "Push is not set up" });
  if (!await sameSecret(request.headers.get("x-push-secret") ?? "", config.secret)) {
    return reply(401, { error: "Not allowed" });
  }

  const { notification_id: id } = await request.json().catch(() => ({}));
  if (typeof id !== "string") return reply(400, { error: "notification_id is required" });
  const notification = await store.notification(id);
  if (!notification) return reply(404, { error: "Notification not found" });
  const devices = await store.deviceTokens(notification.user_id);
  if (devices.length === 0) return reply(200, { sent: 0, gone: 0, failed: 0 });

  const account: ServiceAccount = JSON.parse(config.serviceAccount);
  const token = await accessToken(account);
  const message = {
    title: notification.title,
    body: notification.body,
    // Firebase accepts only text values here.
    data: {
      ...Object.fromEntries(
        Object.entries(notification.data ?? {}).map(([key, value]) => [key, String(value)]),
      ),
      notification_id: notification.id,
      type: notification.type,
    },
  };
  const results = await Promise.all(
    devices.map((device) => send(account, token, device, message).catch(() => "failed" as const)),
  );
  const gone = devices.filter((_, index) => results[index] === "gone");
  if (gone.length > 0) await store.removeDeviceTokens(gone);
  const count = (result: string) => results.filter((item) => item === result).length;
  return reply(200, { sent: count("sent"), gone: count("gone"), failed: count("failed") });
}
