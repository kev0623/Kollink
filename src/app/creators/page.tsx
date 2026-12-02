import type { Metadata } from "next";
import Link from "next/link";
import { Suspense } from "react";
import { redirect } from "next/navigation";
import { CategoryIcon } from "@/components/directory/CategoryIcon";
import { CREATOR_GRID, CreatorCard } from "@/components/directory/CreatorCard";
import { SearchBar } from "@/components/directory/SearchBar";
import { EmptyState } from "@/components/ui/EmptyState";
import { LinkPending } from "@/components/ui/LinkPending";
import { Pagination } from "@/components/ui/Pagination";
import { Skeleton } from "@/components/ui/Skeleton";
import { btn, h1, linkPending } from "@/components/ui/styles";
import {
  directorySortsFor, PUBLIC_CREATORS_PAGE_SIZE, directoryHeading, directoryHref, hasDirectoryFilter, parseDirectoryQuery,
  type DirectoryQuery,
} from "@/lib/creators/directory";
import { getCurrentUser } from "@/lib/auth/current-user";
import { loadPublicCreators } from "@/lib/creators/directory-load";
import { formatNumber } from "@/lib/format";
import { CATEGORIES } from "@/lib/options";
import { pageOverflow } from "@/lib/paging";
import { T } from "@/components/i18n/T";
import { optionLabel } from "@/lib/lang";
import { SITE_NAME } from "@/lib/site";

type Props = { searchParams: Promise<Record<string, string | string[] | undefined>> };

export const metadata: Metadata = {
  title: "找創作者",
  description: `瀏覽 ${SITE_NAME} 上通過審核的台灣 IG 創作者，依類別、地區、粉絲數與評價篩選。`,
  alternates: { canonical: "/creators" },
};

export default function CreatorsPage({ searchParams }: Props) {
  return (
    <div className="pt-4 md:pt-8">
      <h1 className={h1}><T zh="找創作者" en="Find creators" /></h1>
      <p className="mt-2 max-w-[560px] text-sm text-muted"><T zh="每一位都經過平台人工審核，作品與報價公開。粉絲數登入後顯示；邀請合作需要品牌帳號，註冊免費。" en="Every creator is reviewed by a person. Work and rates are public; follower counts appear after login. Inviting needs a brand account, which is free." /></p>
      <Suspense fallback={<ResultsSkeleton />}>
        <Results searchParams={searchParams} />
      </Suspense>
    </div>
  );
}

async function Results({ searchParams }: Props) {
  const q = parseDirectoryQuery(await searchParams);
  const [me, { items, total }] = await Promise.all([getCurrentUser(), loadPublicCreators(q)]);
  // 網址的頁數超過最後一頁：改到最後一頁
  const last = pageOverflow(q.page, total, PUBLIC_CREATORS_PAGE_SIZE);
  if (last !== null) redirect(directoryHref({ ...q, page: last }));
  const with_ = (over: Partial<DirectoryQuery>) => directoryHref({ ...q, page: 1, ...over });
  return (
    <>
      <div className="mt-6"><SearchBar q={q.q} platform={q.platform} category={q.category} /></div>
      <nav aria-label="類別 Categories" className="scroll-fade-x mt-4 flex gap-1 overflow-x-auto border-b border-line">
        {[null, ...CATEGORIES].map((c) => {
          const on = q.category === c;
          return (
            <Link
              key={c ?? "all"} href={with_({ category: c })} aria-current={on ? "page" : undefined}
              className={`${linkPending} -mb-px flex min-h-[64px] min-w-[68px] shrink-0 flex-col items-center justify-center gap-1 border-b-2 px-3 pb-2 pt-1 text-xs font-semibold transition-colors duration-150 ${
                on ? "border-ink text-ink" : "border-transparent text-muted hover:border-line-strong hover:text-ink"}`}
            >
              <CategoryIcon category={c} />
              <span className="whitespace-nowrap">{c === null ? <T zh="全部" en="All" /> : <T {...optionLabel(c)} />}</span>
              <LinkPending />
            </Link>
          );
        })}
      </nav>
      <div className="mt-6 flex flex-wrap items-end justify-between gap-x-4 gap-y-2">
        <h2 className="min-w-0 break-words text-lg font-bold text-ink">
          <T {...directoryHeading(q)} /><span className="ml-2 text-sm font-normal tabular-nums text-muted">{formatNumber(total)}<T zh=" 位" en="" /></span>
        </h2>
        <nav aria-label="排序 Sort" className="flex gap-1 text-sm">
          {directorySortsFor(me !== null).map((s) => (
            <Link
              key={s.value} href={with_({ sort: s.value })} aria-current={q.sort === s.value ? "true" : undefined}
              className={`inline-flex min-h-11 items-center rounded-btn px-3 font-semibold ${q.sort === s.value ? "bg-subtle text-ink" : "text-muted hover:text-ink"}`}
            >
              <T {...s.label} />
            </Link>
          ))}
        </nav>
      </div>
      <div className="mt-3">
        {items.length === 0 ? (
          hasDirectoryFilter(q)
            ? <EmptyState text={<T zh="沒有符合條件的創作者。換個關鍵字，或清除篩選看全部。" en="No creators match. Try another keyword, or clear the filters to see everyone." />} action={{ href: directoryHref({ sort: q.sort }), label: <T zh="清除篩選" en="Clear filters" /> }} />
            : <EmptyState text={<T zh="目前還沒有公開的創作者。你是創作者嗎？現在加入，通過審核後就會出現在這裡。" en="No creators are listed yet. Are you one? Join now and you will appear here once approved." />} action={{ href: "/signup?role=creator", label: <T zh="成為創作者" en="Join as a creator" /> }} />
        ) : (
          <ul className={CREATOR_GRID}>
            {items.map((c, i) => <li key={c.handle} className="min-w-0"><CreatorCard c={c} priority={i < 4} signedIn={me !== null} /></li>)}
          </ul>
        )}
      </div>
      <Pagination
        page={q.page} total={total} size={PUBLIC_CREATORS_PAGE_SIZE} unit="位" label="創作者分頁" bilingual unitEn="creators"
        hrefFor={(p) => directoryHref({ ...q, page: p })}
      />
      <aside aria-labelledby="dir-cta" className="mt-12 rounded-card border border-line bg-panel elev-card p-6 md:flex md:items-center md:justify-between md:gap-8 md:p-8">
        <div className="min-w-0">
          <h2 id="dir-cta" className="font-serif text-xl font-bold text-ink md:text-2xl"><T zh="找到適合的人了嗎？" en="Found someone who fits?" /></h2>
          <p className="mt-2 text-sm text-muted"><T zh="註冊品牌帳號就能看粉絲數、直接邀請，或刊登招募讓創作者來報名。款項由平台保管，交稿通過才撥出。" en="With a brand account you can see follower counts, invite creators directly, or post a brief for them to apply. We hold the payment until the work is approved." /></p>
        </div>
        <div className="mt-5 flex shrink-0 flex-wrap gap-3 md:mt-0">
          <Link href="/signup?role=brand" className={btn.primary}><T zh="註冊品牌帳號" en="Create a brand account" /></Link>
          <Link href="/signup?role=creator" className={btn.secondary}><T zh="我是創作者" en="I'm a creator" /></Link>
        </div>
      </aside>
    </>
  );
}

function ResultsSkeleton() {
  return (
    <div aria-busy="true" className="mt-6">
      <p className="sr-only">載入中…</p>
      <Skeleton className="h-[60px] w-full rounded-btn" />
      <Skeleton className="mt-3 h-11 w-full" />
      <div className={`${CREATOR_GRID} mt-16`}>
        {Array.from({ length: 8 }, (_, i) => <Skeleton key={i} className="aspect-[4/6] w-full rounded-card" />)}
      </div>
    </div>
  );
}
