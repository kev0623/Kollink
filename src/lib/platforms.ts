import { MAX_FOLLOWER_COUNT } from "./validation/onboarding";

// 創作者經營的平台。規則與 supabase/migrations/20261206000100_creator_platforms.sql 的 check_platforms 一致；資料庫是最後防線。

export const PLATFORM_IDS = ["instagram", "youtube", "threads", "tiktok"] as const;
export type PlatformId = (typeof PLATFORM_IDS)[number];

type PlatformDef = {
  id: PlatformId;
  label: { zh: string; en: string };
  /** 帳號格式（已去掉前面的 @） */
  re: RegExp;
  placeholder: string;
  url: (username: string) => string;
};

export const PLATFORMS: readonly PlatformDef[] = [
  { id: "instagram", label: { zh: "Instagram", en: "Instagram" }, re: /^[A-Za-z0-9_.]{1,30}$/, placeholder: "@your.ig",
    url: (u) => `https://www.instagram.com/${u}/` },
  { id: "youtube", label: { zh: "YouTube", en: "YouTube" }, re: /^[A-Za-z0-9_.-]{3,30}$/, placeholder: "@yourchannel",
    url: (u) => `https://www.youtube.com/@${u}` },
  { id: "threads", label: { zh: "Threads", en: "Threads" }, re: /^[A-Za-z0-9_.]{1,30}$/, placeholder: "@your.threads",
    url: (u) => `https://www.threads.com/@${u}` },
  { id: "tiktok", label: { zh: "抖音", en: "TikTok" }, re: /^[A-Za-z0-9_.]{2,24}$/, placeholder: "@your.tiktok",
    url: (u) => `https://www.tiktok.com/@${u}` },
];

export function isPlatformId(v: unknown): v is PlatformId {
  return typeof v === "string" && (PLATFORM_IDS as readonly string[]).includes(v);
}

export function platformDef(id: PlatformId): PlatformDef {
  return PLATFORMS.find((p) => p.id === id)!;
}

/** 去掉前後空白與開頭的 @；貼上完整網址時取出帳號。 */
export function normalizePlatformUsername(v: string): string {
  let s = v.trim();
  const m = s.match(/^(?:https?:\/\/)?(?:www\.|m\.)?(?:instagram\.com|youtube\.com|threads\.(?:net|com)|tiktok\.com)\/@?([^/?#]+)/i);
  if (m) s = m[1];
  return s.replace(/^@/, "");
}

/** 報價項目：每個平台各自的合作形式，最後是不分平台的「產品互惠」。字串會存進資料庫，不能改（舊資料用的是前三個與產品互惠）。 */
export const RATE_ITEMS: readonly { type: string; platform: PlatformId | null; label: string; hint?: string }[] = [
  { type: "IG 貼文", platform: "instagram", label: "貼文" },
  { type: "Reels", platform: "instagram", label: "Reels" },
  { type: "限時動態", platform: "instagram", label: "限時動態" },
  { type: "YouTube 影片", platform: "youtube", label: "專屬影片", hint: "整支影片都在介紹產品" },
  { type: "YouTube 置入", platform: "youtube", label: "影片置入", hint: "在影片中段介紹產品" },
  { type: "Shorts", platform: "youtube", label: "Shorts" },
  { type: "Threads 貼文", platform: "threads", label: "貼文" },
  { type: "抖音短影音", platform: "tiktok", label: "短影音" },
  { type: "產品互惠", platform: null, label: "產品互惠", hint: "只收產品、不收費用可以填 0" },
];

/** 這些平台可以選的報價項目（依 RATE_ITEMS 的順序）。 */
export function rateTypesFor(platforms: readonly PlatformId[]): string[] {
  return RATE_ITEMS.filter((r) => r.platform === null || platforms.includes(r.platform)).map((r) => r.type);
}

export type PlatformEntry = { platform: PlatformId; username: string; followers: string };

/** 錯誤的欄位名稱：platforms（整體）、platform:<id>（帳號）、followers:<id>（粉絲數）。 */
export function validatePlatforms(entries: readonly PlatformEntry[]): Record<string, string> | null {
  const e: Record<string, string> = {};
  if (entries.length < 1) e.platforms = "至少選一個平台";
  else if (new Set(entries.map((x) => x.platform)).size !== entries.length) e.platforms = "平台重複了";
  for (const x of entries) {
    const def = platformDef(x.platform);
    if (!def.re.test(normalizePlatformUsername(x.username))) e[`platform:${x.platform}`] = `請填寫正確的 ${def.label.zh} 帳號`;
    const f = x.followers.replace(/[,，\s]/g, "");
    if (!/^\d{1,9}$/.test(f)) e[`followers:${x.platform}`] = "請填寫粉絲數（整數）";
    else if (Number(f) > MAX_FOLLOWER_COUNT) e[`followers:${x.platform}`] = "粉絲數不能超過 1 億";
  }
  return Object.keys(e).length ? e : null;
}

/** 送給資料庫的格式。呼叫前必須先通過 validatePlatforms。 */
export function platformsPayload(entries: readonly PlatformEntry[]): { platform: PlatformId; username: string; follower_count: number }[] {
  return entries.map((x) => ({
    platform: x.platform,
    username: normalizePlatformUsername(x.username),
    follower_count: Number(x.followers.replace(/[,，\s]/g, "")),
  }));
}

/** 表單格式：勾選的平台各有 platform:<id>（帳號）與 followers:<id>（粉絲數）兩個欄位；有帳號欄位就代表勾選。 */
export function parsePlatformsForm(fd: FormData): PlatformEntry[] {
  const out: PlatformEntry[] = [];
  for (const id of PLATFORM_IDS) {
    const u = fd.get(`platform:${id}`);
    if (typeof u !== "string") continue;
    const f = fd.get(`followers:${id}`);
    out.push({ platform: id, username: u, followers: typeof f === "string" ? f : "" });
  }
  return out;
}
