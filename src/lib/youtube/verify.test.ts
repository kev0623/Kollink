import { describe, expect, it } from "vitest";
import { buildYoutubeAuthorizeUrl, isYoutubeResult, parseMyChannel, readYoutubeConfig, YT_SCOPE } from "./verify";

describe("YouTube 驗證", () => {
  it("兩個環境變數都有才啟用", () => {
    expect(readYoutubeConfig({ YOUTUBE_OAUTH_CLIENT_ID: "id" })).toBeNull();
    expect(readYoutubeConfig({ YOUTUBE_OAUTH_CLIENT_ID: " id ", YOUTUBE_OAUTH_CLIENT_SECRET: "s" })).toEqual({ clientId: "id", clientSecret: "s" });
  });
  it("授權網址只要唯讀權限、帶 state", () => {
    const u = new URL(buildYoutubeAuthorizeUrl({ clientId: "cid", redirectUri: "https://x.test/cb", state: "st" }));
    expect(u.searchParams.get("scope")).toBe(YT_SCOPE);
    expect(u.searchParams.get("state")).toBe("st");
    expect(u.searchParams.get("redirect_uri")).toBe("https://x.test/cb");
    expect(u.searchParams.get("response_type")).toBe("code");
  });
  it("取出 @handle 與訂閱數", () => {
    expect(parseMyChannel({ items: [{ snippet: { customUrl: "@MeiTube" }, statistics: { subscriberCount: "12345" } }] }))
      .toEqual({ handle: "MeiTube", subscribers: 12345 });
  });
  it("隱藏訂閱數記為 0", () => {
    expect(parseMyChannel({ items: [{ snippet: { customUrl: "@mei" + "tube" }, statistics: { hiddenSubscriberCount: true } }] }))
      .toEqual({ handle: "meitube", subscribers: 0 });
  });
  it("沒有頻道、沒有 @handle", () => {
    expect(parseMyChannel({ items: [] })).toEqual({ error: "no_channel" });
    expect(parseMyChannel(null)).toEqual({ error: "no_channel" });
    expect(parseMyChannel({ items: [{ snippet: {} }] })).toEqual({ error: "no_handle" });
  });
  it("結果代碼白名單", () => {
    expect(isYoutubeResult("ok")).toBe(true);
    expect(isYoutubeResult("toString")).toBe(false);
  });
});
