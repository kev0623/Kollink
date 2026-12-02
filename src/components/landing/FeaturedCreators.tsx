import Link from "next/link";
import { Suspense } from "react";
import { Star } from "lucide-react";
import { creatorMediaUrl } from "@/lib/creator-media";
import { formatNumber, formatTwd, initialOf } from "@/lib/format";
import { formatRating } from "@/lib/reviews/view";
import { T, TList } from "@/components/i18n/T";
import { optionLabel } from "@/lib/lang";
import { platformDef } from "@/lib/platforms";
import { PlatformIcon } from "@/components/ui/PlatformIcon";
import { DIRECTORY_PATH, type DirectoryCreator } from "@/lib/creators/directory";
import { loadFeatured } from "@/lib/creators/directory-load";
import { getCurrentUser } from "@/lib/auth/current-user";

const COUNT = 4;
const GRID = "mx-auto mt-6 grid max-w-[1040px] grid-cols-2 gap-3 md:mt-8 md:gap-4 lg:grid-cols-4";

/**
 * 主視覺裡的創作者卡片：最新通過審核的幾位。還沒有任何公開的創作者時不顯示、也不佔位置
 * （fallback 是空的：資料晚一點到時卡片才出現，下面的按鈕往下移一次）。
 */
export function FeaturedCreators() {
  return (
    <Suspense fallback={null}>
      <Loaded />
    </Suspense>
  );
}

/**
 * 主視覺大標上方的狀態徽章：目前公開的創作者人數（從資料算，沒有人時不顯示）。
 * 外層固定高度：數字晚一點到時大標不會被往下推。
 */
export function CreatorCountBadge() {
  return (
    <div className="mb-4 flex h-9 items-center justify-center md:mb-5">
      <Suspense fallback={null}><Count /></Suspense>
    </div>
  );
}

async function Count() {
  const { total } = await loadFeatured(COUNT);
  if (total === 0) return null;
  return (
    <Link href={DIRECTORY_PATH} className="inline-flex h-9 items-center gap-2 rounded-btn border border-line bg-surface/80 px-4 text-sm font-semibold text-ink transition-colors duration-150 hover:border-line-strong">
      <span aria-hidden="true" className="h-2 w-2 rounded-full bg-success" />
      <T zh={`目前有 ${formatNumber(total)} 位創作者通過審核`} en={`${formatNumber(total)} reviewed creators right now`} />
    </Link>
  );
}

async function Loaded() {
  const [{ items }, me] = await Promise.all([loadFeatured(COUNT), getCurrentUser()]);
  if (items.length === 0) return null;
  return (
    <section aria-labelledby="featured-title">
      <h2 id="featured-title" className="sr-only"><T zh="剛加入的創作者" en="Recently joined creators" /></h2>
      <ul className={GRID}>
        {items.map((c) => <li key={c.handle} className="min-w-0"><HeroCard c={c} signedIn={me !== null} /></li>)}
      </ul>
      <p className="mt-4 text-center">
        <Link href={DIRECTORY_PATH} className="inline-flex min-h-11 items-center text-sm font-bold text-ink underline underline-offset-4 hover:text-accent"><T zh="看全部創作者" en="See all creators" /></Link>
      </p>
    </section>
  );
}

/** 整張都是圖的卡片：左上角粉絲數、右上角經營的平台，名字與類別疊在下方的漸層上，右下角是起價（沒有報價顯示「待議」）（漸層與文字都用底色／文字色 token，深淺色都讀得到）。 */
function HeroCard({ c, signedIn }: { c: DirectoryCreator; signedIn: boolean }) {
  const image = creatorMediaUrl(c.coverPath) ?? creatorMediaUrl(c.avatarPath);
  return (
    <Link
      href={`/c/${c.handle}`}
      className="group relative block aspect-[4/5] overflow-hidden rounded-card bg-panel outline-none focus-visible:ring-2 focus-visible:ring-focus"
    >
      {image ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={image} alt="" className="absolute inset-0 h-full w-full object-cover transition-transform duration-500 ease-out group-hover:scale-[1.03]" />
      ) : (
        <div aria-hidden="true" className="absolute inset-0 flex items-center justify-center pb-10 font-serif text-7xl font-bold text-line-strong">
          {initialOf(c.displayName)}
        </div>
      )}
      {c.followerCount !== null && (
        <span className="absolute left-2 top-2 rounded-btn bg-bg/85 px-2.5 py-1 text-xs font-bold tabular-nums text-ink">
          {formatNumber(c.followerCount)}<T zh=" 粉絲" en=" followers" />
        </span>
      )}
      {c.platforms.length > 0 && (
        <span className="absolute right-2 top-2 inline-flex items-center gap-1.5 rounded-btn bg-bg/85 px-2.5 py-1.5 text-ink">
          {c.platforms.map((p) => <PlatformIcon key={p} platform={p} size={14} />)}
          <span className="sr-only"><T zh="經營平台：" en="Platforms: " />{c.platforms.map((p) => platformDef(p).label.zh).join("、")}</span>
        </span>
      )}
      <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-bg via-bg/85 to-transparent px-3 pb-3 pt-12 md:px-4 md:pb-4">
        <p className="flex items-center justify-between gap-2">
          <span className="min-w-0 truncate font-bold text-ink group-hover:underline group-hover:underline-offset-4">{c.displayName}</span>
          {c.rating !== null && (
            <span className="inline-flex shrink-0 items-center gap-0.5 text-sm font-semibold tabular-nums text-ink">
              <Star size={13} strokeWidth={1.5} aria-hidden="true" className="fill-current text-primary" />
              {formatRating(c.rating)}<span className="sr-only"><T zh=" 顆星" en=" stars" /></span>
            </span>
          )}
        </p>
        <p className="mt-0.5 flex items-center justify-between gap-2 text-xs text-muted">
          <span className="min-w-0 truncate">{c.categories.length > 0 ? <TList items={c.categories.map(optionLabel)} /> : c.region ? <T {...optionLabel(c.region)} /> : null}</span>
          {!signedIn ? (
            // 報價登入後才看得到（資料庫對訪客回傳 null）
            <span className="shrink-0 text-xs font-bold text-ink"><T zh="登入看報價" en="Sign in for rates" /></span>
          ) : c.minPrice !== null ? (
            <span className="shrink-0 text-sm font-bold tabular-nums text-ink">{formatTwd(c.minPrice)}<span className="ml-0.5 text-xs font-normal text-muted"><T zh="起" en="+" /></span></span>
          ) : (
            // 沒有報價＝創作者選了報價待議
            <span className="shrink-0 text-sm font-bold text-ink"><T zh="待議" en="Negotiable" /></span>
          )}
        </p>
      </div>
    </Link>
  );
}
