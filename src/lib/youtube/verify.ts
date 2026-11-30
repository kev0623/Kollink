// YouTube 頻道驗證：創作者用 Google 帳號授權（唯讀），伺服器向 YouTube Data API 讀「我的頻道」，
// 確認頻道是本人的，並取得實際的帳號代稱（@handle）與訂閱數。只用一次 access token，用完就撤銷，不保存。

export const YT_AUTHORIZE_URL = "https://accounts.google.com/o/oauth2/v2/auth";
export const YT_TOKEN_URL = "https://oauth2.googleapis.com/token";
export const YT_REVOKE_URL = "https://oauth2.googleapis.com/revoke";
export const YT_CHANNELS_URL = "https://www.googleapis.com/youtube/v3/channels?part=snippet,statistics&mine=true";
export const YT_SCOPE = "https://www.googleapis.com/auth/youtube.readonly";
export const YT_CALLBACK_PATH = "/creator/verify/youtube/callback";
export const YT_COOKIE_PATH = "/creator/verify/youtube";
export const YT_STATE_COOKIE = "kl_yt_state";
export const YT_COOKIE_TTL = 600;

/** 驗證後回到的頁面與結果代碼（/creator/me?youtube=<code>#account）。 */
export type YoutubeResult = "ok" | "cancelled" | "no_channel" | "no_handle" | "failed" | "unavailable";
export const YT_RESULT_MESSAGE: Record<YoutubeResult, string> = {
  ok: "YouTube 頻道已驗證，帳號與訂閱數已更新成頻道上的資料。",
  cancelled: "已取消 YouTube 授權，沒有任何變更。",
  no_channel: "這個 Google 帳號沒有 YouTube 頻道。請改選擁有頻道的帳號再試一次。",
  no_handle: "你的頻道還沒有設定帳號代稱（@開頭的名稱）。請先到 YouTube 設定後再試一次。",
  failed: "驗證沒有完成，請稍後再試。",
  unavailable: "YouTube 驗證目前還沒開放。",
};
export function isYoutubeResult(v: unknown): v is YoutubeResult {
  return typeof v === "string" && Object.hasOwn(YT_RESULT_MESSAGE, v);
}

type Env = Record<string, string | undefined>;
export type YoutubeConfig = { clientId: string; clientSecret: string };

/** 兩個都有才啟用。CLIENT_SECRET 只能在伺服器端，絕對不要加 NEXT_PUBLIC_ 前綴。 */
export function readYoutubeConfig(env: Env = process.env): YoutubeConfig | null {
  const clientId = env.YOUTUBE_OAUTH_CLIENT_ID?.trim();
  const clientSecret = env.YOUTUBE_OAUTH_CLIENT_SECRET?.trim();
  return clientId && clientSecret ? { clientId, clientSecret } : null;
}

export function buildYoutubeAuthorizeUrl(p: { clientId: string; redirectUri: string; state: string }): string {
  const q = new URLSearchParams({
    client_id: p.clientId,
    redirect_uri: p.redirectUri,
    response_type: "code",
    scope: YT_SCOPE,
    state: p.state,
    access_type: "online",
    include_granted_scopes: "false",
    // 有多個 Google 帳號時讓創作者選擁有頻道的那個
    prompt: "select_account",
  });
  return `${YT_AUTHORIZE_URL}?${q.toString()}`;
}

export type MyChannel = { handle: string; subscribers: number };

/** 解析 channels.list(mine=true) 的回應。沒有頻道、沒有 @handle 分別回傳錯誤代碼。隱藏訂閱數時記為 0。 */
export function parseMyChannel(body: unknown): MyChannel | { error: "no_channel" | "no_handle" } {
  const items = (body as { items?: unknown })?.items;
  const ch = Array.isArray(items) ? (items[0] as Record<string, unknown> | undefined) : undefined;
  if (!ch) return { error: "no_channel" };
  const custom = (ch.snippet as { customUrl?: unknown } | undefined)?.customUrl;
  const handle = typeof custom === "string" ? custom.trim().replace(/^@/, "") : "";
  if (!/^[A-Za-z0-9_.-]{3,30}$/.test(handle)) return { error: "no_handle" };
  const stats = ch.statistics as { subscriberCount?: unknown; hiddenSubscriberCount?: unknown } | undefined;
  const n = stats?.hiddenSubscriberCount === true ? 0 : Number(stats?.subscriberCount ?? 0);
  return { handle, subscribers: Number.isFinite(n) && n >= 0 ? Math.min(Math.floor(n), 100_000_000) : 0 };
}

/** 用授權碼換 access token。失敗回傳 null（原因只記在伺服器 log，不回給使用者）。 */
export async function exchangeYoutubeCode(p: { code: string; redirectUri: string } & YoutubeConfig): Promise<string | null> {
  if (!p.code) return null;
  const res = await fetch(YT_TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      code: p.code, client_id: p.clientId, client_secret: p.clientSecret, redirect_uri: p.redirectUri, grant_type: "authorization_code",
    }),
    cache: "no-store",
  });
  if (!res.ok) {
    console.error("[youtube] token exchange failed", res.status);
    return null;
  }
  const body = (await res.json().catch(() => null)) as { access_token?: unknown } | null;
  return typeof body?.access_token === "string" ? body.access_token : null;
}

export async function fetchMyChannel(accessToken: string): Promise<MyChannel | { error: "no_channel" | "no_handle" | "failed" }> {
  const res = await fetch(YT_CHANNELS_URL, { headers: { Authorization: `Bearer ${accessToken}` }, cache: "no-store" });
  if (!res.ok) {
    console.error("[youtube] channels.list failed", res.status);
    return { error: "failed" };
  }
  return parseMyChannel(await res.json().catch(() => null));
}

/** 用完就撤銷，不留授權。失敗不影響結果。 */
export async function revokeYoutubeToken(accessToken: string): Promise<void> {
  await fetch(YT_REVOKE_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ token: accessToken }),
    cache: "no-store",
  }).catch(() => undefined);
}
