import { connection, type NextRequest } from "next/server";
import { revalidatePath } from "next/cache";
import { getCurrentUser } from "@/lib/auth/current-user";
import { relativeRedirect } from "@/lib/auth/relative-redirect";
import { lineOrigin, secureCookie } from "@/lib/auth/line/config";
import { safeEqual } from "@/lib/auth/line/sealed-cookie";
import { createAdminClient } from "@/lib/supabase/admin";
import {
  exchangeYoutubeCode, fetchMyChannel, readYoutubeConfig, revokeYoutubeToken,
  YT_CALLBACK_PATH, YT_COOKIE_PATH, YT_STATE_COOKIE, type YoutubeResult,
} from "@/lib/youtube/verify";

/**
 * GET /creator/verify/youtube/callback：Google 授權後導回。
 * state 要和 cookie 相同、而且 cookie 綁定的是目前登入的人（只能用一次）→ 換 access token → 讀「我的頻道」→
 * 由伺服器（service_role）呼叫 verify_youtube_channel 寫入 → 撤銷 token。結果顯示在 /creator/me 的帳號區。
 */
export async function GET(request: NextRequest) {
  await connection();
  const origin = lineOrigin(process.env.SITE_URL, request.nextUrl);
  const finish = (result: YoutubeResult) => {
    const res = relativeRedirect(`/creator/me?youtube=${result}#account`, 303, { "Cache-Control": "private, no-store" });
    res.cookies.set(YT_STATE_COOKIE, "", {
      httpOnly: true, sameSite: "lax", secure: origin ? secureCookie(origin) : true, path: YT_COOKIE_PATH, maxAge: 0,
    });
    return res;
  };

  const config = readYoutubeConfig();
  if (!config || !origin) return finish("unavailable");
  const me = await getCurrentUser();
  if (!me?.creator) return finish("failed");

  const params = request.nextUrl.searchParams;
  const [savedState, savedUid] = (request.cookies.get(YT_STATE_COOKIE)?.value ?? "").split(".");
  const state = params.get("state") ?? "";
  if (!savedState || !state || !safeEqual(state, savedState) || savedUid !== me.id) {
    console.error("[youtube] state mismatch");
    return finish("failed");
  }
  if (params.get("error")) return finish(params.get("error") === "access_denied" ? "cancelled" : "failed");

  const token = await exchangeYoutubeCode({ code: params.get("code") ?? "", redirectUri: `${origin}${YT_CALLBACK_PATH}`, ...config });
  if (!token) return finish("failed");
  try {
    const channel = await fetchMyChannel(token);
    if ("error" in channel) return finish(channel.error);
    const { error } = await createAdminClient().rpc("verify_youtube_channel", {
      p_creator_id: me.id, p_username: channel.handle, p_follower_count: channel.subscribers,
    });
    if (error) {
      console.error("[youtube] verify_youtube_channel failed", error.code, error.message);
      return finish("failed");
    }
    revalidatePath("/creator", "layout");
    return finish("ok");
  } finally {
    await revokeYoutubeToken(token);
  }
}
