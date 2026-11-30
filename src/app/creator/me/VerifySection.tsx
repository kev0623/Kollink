import { Suspense } from "react";
import { BadgeCheck } from "lucide-react";
import type { CurrentUser } from "@/lib/auth/current-user";
import { platformDef } from "@/lib/platforms";
import { readYoutubeConfig } from "@/lib/youtube/verify";
import { CopyButton } from "@/components/ui/CopyButton";
import { PlatformIcon } from "@/components/ui/PlatformIcon";
import { SupportLink } from "@/components/ui/SupportLink";
import { btn, cardPad } from "@/components/ui/styles";
import { YoutubeResultNotice } from "./YoutubeResultNotice";

/**
 * 取得「已驗證」標章（選填）：YouTube 可以用 Google 帳號授權當場驗證；其他平台把驗證碼放進自我介紹，由管理員核對。
 */
export function VerifySection({ creator, code }: { creator: NonNullable<CurrentUser["creator"]>; code: string | null }) {
  const verified = creator.platforms.filter((p) => p.verified);
  const youtubeVerified = verified.some((p) => p.platform === "youtube");
  const youtubeOn = readYoutubeConfig() !== null;
  const others = creator.platforms.filter((p) => p.platform !== "youtube" && !p.verified);
  return (
    <div className={`${cardPad} space-y-4`}>
      <div>
        <h3 className="text-lg font-bold text-ink">已驗證標章（選填）</h3>
        <p className="mt-1 text-sm text-muted">確認帳號是你本人的，公開頁和搜尋結果會顯示「已驗證」，品牌比較放心。不驗證也可以接案。</p>
      </div>
      <Suspense><YoutubeResultNotice /></Suspense>
      {verified.length > 0 && (
        <ul className="flex flex-wrap gap-2">
          {verified.map((p) => (
            <li key={p.platform} className="inline-flex min-h-9 items-center gap-1.5 rounded-btn bg-success-soft px-3 text-sm font-bold text-success">
              <PlatformIcon platform={p.platform} size={16} />{platformDef(p.platform).label.zh}<BadgeCheck size={15} strokeWidth={1.75} aria-hidden="true" />已驗證
            </li>
          ))}
        </ul>
      )}
      {youtubeOn && !youtubeVerified && (
        <div className="space-y-2 border-t border-line pt-4">
          <p className="text-sm font-bold text-ink">YouTube：用 Google 帳號驗證</p>
          <p className="text-sm text-muted">登入擁有頻道的 Google 帳號並同意唯讀授權，我們會讀取頻道的帳號代稱和訂閱數，當場完成驗證。不會發影片或改任何東西，授權用完就撤銷。</p>
          <a href="/creator/verify/youtube/start" className={btn.secondary}><PlatformIcon platform="youtube" size={18} />用 YouTube 驗證</a>
        </div>
      )}
      {code && others.length > 0 && (
        <div className="space-y-2 border-t border-line pt-4">
          <p className="text-sm font-bold text-ink">{others.map((p) => platformDef(p.platform).label.zh).join("、")}：自我介紹放驗證碼</p>
          <p className="text-sm text-muted">
            把驗證碼暫時加到其中一個帳號的自我介紹。{creator.status === "approved" ? "放好後聯絡我們，我們核對後會幫你標上。" : "審核時我們會一起核對。"}核對完就可以刪掉。
          </p>
          <span className="inline-flex flex-wrap items-center gap-2">
            <b className="rounded-input border border-line-strong bg-surface px-3 py-1 font-mono text-base tracking-[0.3em] text-ink">{code}</b>
            <CopyButton text={code} label="複製驗證碼" />
          </span>
          {creator.status === "approved" && <SupportLink subject="平台驗證" />}
        </div>
      )}
    </div>
  );
}
