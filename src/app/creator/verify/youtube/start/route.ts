import { connection, type NextRequest, NextResponse } from "next/server";
import { getCurrentUser } from "@/lib/auth/current-user";
import { relativeRedirect } from "@/lib/auth/relative-redirect";
import { lineOrigin, secureCookie } from "@/lib/auth/line/config";
import { randomToken } from "@/lib/auth/line/sealed-cookie";
import {
  buildYoutubeAuthorizeUrl, readYoutubeConfig, YT_CALLBACK_PATH, YT_COOKIE_PATH, YT_COOKIE_TTL, YT_STATE_COOKIE,
} from "@/lib/youtube/verify";

/**
 * GET /creator/verify/youtube/start：已登入的創作者才能用。產生 state，存進 10 分鐘的 httpOnly cookie（綁定使用者），
 * 導到 Google 授權頁（只要 YouTube 唯讀權限）。除了這個暫存 cookie 沒有任何副作用。
 */
export async function GET(request: NextRequest) {
  await connection();
  const me = await getCurrentUser();
  if (!me) return relativeRedirect(`/login?next=${encodeURIComponent("/creator/me#account")}`, 303);
  if (!me.creator) return relativeRedirect("/", 303);
  const config = readYoutubeConfig();
  const origin = lineOrigin(process.env.SITE_URL, request.nextUrl);
  if (!config || !origin) return relativeRedirect("/creator/me?youtube=unavailable#account", 303);

  const state = randomToken();
  const res = NextResponse.redirect(
    buildYoutubeAuthorizeUrl({ clientId: config.clientId, redirectUri: `${origin}${YT_CALLBACK_PATH}`, state }), 303,
  );
  res.headers.set("Cache-Control", "private, no-store");
  res.cookies.set(YT_STATE_COOKIE, `${state}.${me.id}`, {
    httpOnly: true, sameSite: "lax", secure: secureCookie(origin), path: YT_COOKIE_PATH, maxAge: YT_COOKIE_TTL,
  });
  return res;
}
