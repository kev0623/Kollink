"use client";

import { useState } from "react";
import { ChevronDown, LayoutGrid, Search } from "lucide-react";
import { PlatformIcon } from "@/components/ui/PlatformIcon";
import { T } from "@/components/i18n/T";
import { useLang } from "@/components/i18n/useLang";
import { PLATFORMS, isPlatformId, type PlatformId } from "@/lib/platforms";
import { DIRECTORY_PATH, DIRECTORY_QUERY_MAX } from "@/lib/creators/directory";

/**
 * 搜尋列（首頁與 /creators 共用）：一般的 GET 表單，沒有 JavaScript 也能用（那時是中文）。
 * 一個膠囊裡放平台、關鍵字、送出；手機上平台收到第二行。已選的類別（下方那排圖示）用隱藏欄位帶著，搜尋時不會被清掉。
 * <option> 與 placeholder 放不了雙語的 <span>，所以依目前語言輸出；送出的值是平台 id。
 */
export function SearchBar({ q = "", platform = null, category = null, autoFocus }: {
  q?: string; platform?: PlatformId | null; category?: string | null; autoFocus?: boolean;
}) {
  const en = useLang() === "en";
  // 只用來換左邊的圖示；送出的值仍是 <select> 自己的值
  const [picked, setPicked] = useState<string>(platform ?? "");
  return (
    <form action={DIRECTORY_PATH} method="get" role="search" aria-label={en ? "Search creators" : "搜尋創作者"}
      className="flex flex-wrap items-stretch gap-2 rounded-card border border-line-strong bg-surface p-2 elev-pop transition-[border-color] duration-150 focus-within:border-ink sm:flex-nowrap sm:rounded-btn">
      {category && <input type="hidden" name="category" value={category} />}
      <label className="sr-only" htmlFor="dir-platform"><T zh="平台" en="Platform" /></label>
      {/* 原生 <select>（鍵盤、手機的選擇器都照系統），外觀改成跟膠囊融在一起：左邊是平台圖示、右邊細箭頭、跟關鍵字之間一條分隔線 */}
      <div className="relative flex min-w-0 flex-1 items-center sm:w-40 sm:flex-none">
        <span aria-hidden="true" className="pointer-events-none absolute left-3.5 flex text-ink">
          {isPlatformId(picked) ? <PlatformIcon platform={picked} size={18} /> : <LayoutGrid size={18} strokeWidth={1.75} />}
        </span>
        <select
          id="dir-platform" name="platform" value={picked} onChange={(e) => setPicked(e.target.value)}
          className="h-11 w-full min-w-0 cursor-pointer appearance-none truncate rounded-btn bg-transparent pl-10 pr-9 text-sm font-bold text-ink outline-none transition-colors duration-150 hover:bg-subtle focus-visible:ring-2 focus-visible:ring-focus"
        >
          <option value="">{en ? "All platforms" : "全部平台"}</option>
          {PLATFORMS.map((p) => <option key={p.id} value={p.id}>{p.label[en ? "en" : "zh"]}</option>)}
        </select>
        <ChevronDown aria-hidden="true" size={16} strokeWidth={2} className="pointer-events-none absolute right-3 text-muted" />
        <span aria-hidden="true" className="absolute -right-1 hidden h-6 w-px bg-line sm:block" />
      </div>
      <label className="sr-only" htmlFor="dir-q"><T zh="關鍵字" en="Keyword" /></label>
      <input
        id="dir-q" name="q" type="search" defaultValue={q} maxLength={DIRECTORY_QUERY_MAX} autoFocus={autoFocus}
        placeholder={en ? "Search by creator name" : "輸入創作者的名字"} autoComplete="off" enterKeyHint="search"
        className="order-first h-11 w-full min-w-0 rounded-btn bg-transparent px-3 text-base text-ink outline-none placeholder:text-muted focus-visible:ring-2 focus-visible:ring-focus sm:order-none sm:w-auto sm:flex-1"
      />
      <button type="submit" className="inline-flex h-11 shrink-0 items-center justify-center gap-2 rounded-btn bg-primary px-6 font-bold text-on-primary elev-btn transition-[background-color,transform] duration-150 hover:bg-primary-hover active:scale-[0.98]">
        <Search size={18} strokeWidth={2} aria-hidden="true" /><T zh="搜尋" en="Search" />
      </button>
    </form>
  );
}
