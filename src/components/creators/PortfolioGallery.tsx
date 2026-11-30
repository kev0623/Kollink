"use client";
import { useEffect, useRef, useState } from "react";
import { ChevronLeft, ChevronRight, ExternalLink, X } from "lucide-react";
import { btn } from "@/components/ui/styles";

export type GalleryItem = { src: string; linkUrl: string | null };

/**
 * 公開頁的作品：點圖片放大（原生 <dialog>，Esc 或點旁邊關閉；左右鍵、按鈕換張）。
 * 有 Instagram 連結的作品（登入的人才有）在放大畫面下方提供「在 Instagram 開啟」。
 */
export function PortfolioGallery({ name, items }: { name: string; items: GalleryItem[] }) {
  const ref = useRef<HTMLDialogElement>(null);
  const [open, setOpen] = useState<number | null>(null);
  const n = items.length;

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open !== null && !d.open) d.showModal();
    if (open === null && d.open) d.close();
    // 開著的時候背景不要跟著捲動
    document.documentElement.style.overflow = open !== null ? "hidden" : "";
    return () => { document.documentElement.style.overflow = ""; };
  }, [open]);

  const go = (step: number) => setOpen((i) => (i === null ? i : (i + step + n) % n));
  const cur = open === null ? null : items[open];

  return (
    <>
      <ul className="grid grid-cols-2 gap-2 md:grid-cols-3">
        {items.map((it, i) => (
          <li key={it.src}>
            <button
              type="button" onClick={() => setOpen(i)}
              className="group block w-full overflow-hidden rounded-input outline-none focus-visible:ring-2 focus-visible:ring-focus"
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={it.src} alt={`${name} 的作品 ${i + 1}`} loading="lazy"
                className="aspect-square w-full bg-subtle object-cover transition-transform duration-300 ease-out group-hover:scale-[1.03]"
              />
              <span className="sr-only">（放大）</span>
            </button>
          </li>
        ))}
      </ul>

      <dialog
        ref={ref} aria-label={`${name} 的作品`}
        onClose={() => setOpen(null)}
        onClick={(e) => { if (e.target === e.currentTarget) setOpen(null); }}
        onKeyDown={(e) => {
          if (e.key === "ArrowRight") { e.preventDefault(); go(1); }
          if (e.key === "ArrowLeft") { e.preventDefault(); go(-1); }
        }}
        className="m-auto h-dvh max-h-none w-screen max-w-none bg-transparent p-0 text-ink backdrop:bg-bg/90 backdrop:backdrop-blur-sm"
      >
        {cur && (
          <div className="flex h-full w-full flex-col items-center justify-center gap-3 px-4 pb-[max(16px,env(safe-area-inset-bottom))] pt-[max(16px,env(safe-area-inset-top))]"
            onClick={(e) => { if (e.target === e.currentTarget) setOpen(null); }}>
            <div className="flex w-full max-w-4xl items-center justify-between">
              <p className="text-sm tabular-nums text-muted" aria-live="polite">{(open ?? 0) + 1} / {n}</p>
              <button type="button" onClick={() => setOpen(null)} className={`${btn.icon} bg-surface`} autoFocus>
                <X size={20} strokeWidth={1.75} aria-hidden="true" /><span className="sr-only">關閉</span>
              </button>
            </div>
            <div className="relative flex min-h-0 w-full max-w-4xl flex-1 items-center justify-center">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={cur.src} alt={`${name} 的作品 ${(open ?? 0) + 1}`} className="max-h-full max-w-full rounded-card object-contain" />
              {n > 1 && (
                <>
                  <button type="button" onClick={() => go(-1)} className={`${btn.icon} absolute left-0 bg-surface/90 md:-left-14`}>
                    <ChevronLeft size={22} strokeWidth={1.75} aria-hidden="true" /><span className="sr-only">上一張</span>
                  </button>
                  <button type="button" onClick={() => go(1)} className={`${btn.icon} absolute right-0 bg-surface/90 md:-right-14`}>
                    <ChevronRight size={22} strokeWidth={1.75} aria-hidden="true" /><span className="sr-only">下一張</span>
                  </button>
                </>
              )}
            </div>
            <div className="flex min-h-11 items-center">
              {cur.linkUrl && (
                <a href={cur.linkUrl} target="_blank" rel="noopener noreferrer" className={`${btn.secondary} h-10`}>
                  <ExternalLink size={16} strokeWidth={1.75} aria-hidden="true" />在 Instagram 開啟<span className="sr-only">（另開新分頁）</span>
                </a>
              )}
            </div>
          </div>
        )}
      </dialog>
    </>
  );
}
