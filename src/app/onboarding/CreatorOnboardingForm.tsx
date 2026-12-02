"use client";
import { useActionState, useEffect, useRef, useState, useTransition } from "react";
import { ChevronLeft, Lightbulb, PartyPopper } from "lucide-react";
import { PlatformIcon } from "@/components/ui/PlatformIcon";
import { PlatformFields } from "@/components/forms/PlatformFields";
import { Field } from "@/components/forms/Field";
import { ErrorText } from "@/components/ui/ErrorText";
import { btn, cardPad, input } from "@/components/ui/styles";
import { CategoryPicker } from "@/components/forms/CategoryPicker";
import { REGIONS } from "@/lib/options";
import { PLATFORMS, RATE_ITEMS, rateTypesFor, type PlatformEntry } from "@/lib/platforms";
import { validateCreatorInput } from "@/lib/validation/onboarding";
import { validateRates } from "@/lib/validation/creator-profile";
import type { FormState } from "@/lib/auth/account-errors";
import { OnboardingProgress } from "@/components/auth/OnboardingProgress";
import { checkHandleAction, createCreatorAccountAction } from "./actions";

/** 一步一題：領取網址 → 確認 → 名字 → 平台 → 地區與領域 → 報價（至少一種）。送出後到 /creator/welcome。 */
const STEPS = ["handle", "claimed", "name", "platforms", "about", "rates"] as const;
type Step = (typeof STEPS)[number];
const LAST: Step = "rates";

/** 伺服器回報錯誤的欄位屬於哪一步（回到那一步讓人修正）。 */
const STEP_OF_FIELD: Record<string, Step> = {
  handle: "handle", displayName: "name", platforms: "platforms", region: "about", categories: "about",
};
const stepOfField = (k: string): Step | undefined =>
  STEP_OF_FIELD[k] ?? (k.startsWith("platform:") || k.startsWith("followers:") ? "platforms" : k.startsWith("price:") ? "rates" : undefined);

const TITLES: Record<Step, string> = {
  handle: "領取你的專屬網址",
  claimed: "",
  name: "要怎麼稱呼你？",
  platforms: "你經營哪些平台？",
  about: "你在哪裡、拍什麼內容？",
  rates: "設定你的報價",
};

export function CreatorOnboardingForm({ next, siteHost = "" }: { next: string | null; siteHost?: string }) {
  /** 公開頁網址的前半段：有網站主機名稱就顯示完整網址，不然只有路徑 */
  const prefix = `${siteHost}/c/`;
  const [step, setStep] = useState<Step>("handle");
  const [handle, setHandle] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [platforms, setPlatforms] = useState<PlatformEntry[]>([]);
  const [region, setRegion] = useState("");
  const [categories, setCategories] = useState<string[]>([]);
  const [offered, setOffered] = useState<string[]>([]);
  const [prices, setPrices] = useState<Record<string, string>>({});
  const [negotiable, setNegotiable] = useState(false);
  const [local, setLocal] = useState<Record<string, string>>({});
  const [checking, startCheck] = useTransition();

  const [state, action, pending] = useActionState<FormState, FormData>(async (prev, fd) => {
    const res = await createCreatorAccountAction(prev, fd);
    const first = Object.keys(res.fieldErrors ?? {}).map(stepOfField).find(Boolean);
    if (first) setStep(first);
    setLocal({});
    return res;
  }, {});

  // 換步驟後把焦點移到這一步的標題，鍵盤與報讀軟體才知道內容換了
  const headingRef = useRef<HTMLHeadingElement>(null);
  const firstRender = useRef(true);
  useEffect(() => {
    if (firstRender.current) { firstRender.current = false; return; }
    headingRef.current?.focus();
  }, [step]);

  const fe = { ...(state.fieldErrors ?? {}), ...local };
  const input_ = { displayName, handle, platforms, region, categories };
  /** 報價可以選的項目跟著勾選的平台走 */
  const rateTypes = rateTypesFor(platforms.map((p) => p.platform));
  const chosen = offered.filter((t) => rateTypes.includes(t));

  function go(to: Step) {
    setLocal({});
    setStep(to);
  }
  function back() {
    const i = STEPS.indexOf(step);
    // 「確認網址」只在領取成功後出現一次，往回走時跳過
    const prev = STEPS[i - 1] === "claimed" ? "handle" : STEPS[i - 1];
    if (prev) go(prev);
  }
  /** 只看這一步的欄位有沒有錯。 */
  function errorsFor(fields: string[]): Record<string, string> {
    const all = validateCreatorInput(input_) ?? {};
    return Object.fromEntries(Object.keys(all).filter((k) => fields.includes(k) || fields.some((f) => f.endsWith(":") && k.startsWith(f))).map((k) => [k, all[k]]));
  }
  function advance(fields: string[], to: Step) {
    const errs = errorsFor(fields);
    if (Object.keys(errs).length > 0) { setLocal(errs); return; }
    go(to);
  }
  function claim() {
    const errs = errorsFor(["handle"]);
    if (errs.handle) { setLocal(errs); return; }
    startCheck(async () => {
      const res = await checkHandleAction(handle);
      if ("error" in res) setLocal({ handle: res.error });
      else go("claimed");
    });
  }
  function ratesProblem(): Record<string, string> | null {
    const filled = chosen.map((t) => ({ collabType: t, price: (prices[t] ?? "").replace(/[,，\s]/g, "") }));
    // 待議：只選合作形式，不填價格
    const errs: Record<string, string> = negotiable ? {} : { ...validateRates(filled.filter((r) => r.price !== "")) };
    if (!negotiable) for (const r of filled) if (r.price === "") errs[`price:${r.collabType}`] = "請填價格";
    if (chosen.length === 0) errs.rates = negotiable ? "至少選一種合作形式" : "至少選一種合作形式並填價格";
    return Object.keys(errs).length > 0 ? errs : null;
  }
  function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    if (step === LAST) {
      const errs = ratesProblem();
      if (errs) { e.preventDefault(); setLocal(errs); }
      return; // 沒有錯就交給 action 送出
    }
    e.preventDefault();
    if (step === "handle") claim();
    else if (step === "claimed") go("name");
    else if (step === "name") advance(["displayName"], "platforms");
    else if (step === "platforms") advance(["platforms", "platform:", "followers:"], "about");
    else if (step === "about") advance(["region", "categories"], "rates");
  }
  function toggleType(t: string) {
    setLocal({});
    setOffered((cur) => (cur.includes(t) ? cur.filter((x) => x !== t) : RATE_ITEMS.map((r) => r.type).filter((x) => x === t || cur.includes(x))));
  }

  const busy = pending || checking;
  return (
    <>
      <OnboardingProgress current={step === LAST ? 1 : 0} />
      <form noValidate action={action} onSubmit={onSubmit} className={`space-y-5 ${cardPad}`}>
        {/* 每一步只顯示自己的欄位；其餘的值放在隱藏欄位，最後一步一起送出 */}
        {next && <input type="hidden" name="next" value={next} />}
        <input type="hidden" name="handle" value={handle} />
        <input type="hidden" name="displayName" value={displayName} />
        {step !== "platforms" && platforms.map((p) => (
          <span key={p.platform} hidden>
            <input type="hidden" name={`platform:${p.platform}`} value={p.username} />
            <input type="hidden" name={`followers:${p.platform}`} value={p.followers} />
          </span>
        ))}
        <input type="hidden" name="region" value={region} />
        {step !== "about" && categories.map((c) => <input key={c} type="hidden" name="categories" value={c} />)}
        {chosen.map((t) => <input key={t} type="hidden" name={`price:${t}`} value={negotiable ? "" : (prices[t] ?? "")} />)}
        {chosen.map((t) => <input key={t} type="hidden" name="collabTypes" value={t} />)}
        {negotiable && <input type="hidden" name="negotiable" value="on" />}

        {step !== "handle" && (
          <button type="button" onClick={back} disabled={busy} className={`${btn.icon} -ml-2 bg-subtle`}>
            <ChevronLeft size={20} strokeWidth={1.5} aria-hidden="true" /><span className="sr-only">上一步</span>
          </button>
        )}

        {step === "claimed" ? (
          <div className="space-y-4">
            <span aria-hidden="true" className="flex h-14 w-14 items-center justify-center rounded-card bg-subtle text-ink"><PartyPopper size={26} strokeWidth={1.5} /></span>
            <h2 ref={headingRef} tabIndex={-1} className="break-all text-lg text-ink outline-none"><b>{prefix}{handle}</b> 可以使用</h2>
            <p className="flex items-start gap-2 rounded-input bg-subtle p-3 text-sm text-muted">
              <Lightbulb size={16} strokeWidth={1.5} aria-hidden="true" className="mt-0.5 shrink-0" />
              <span>完成註冊後，這個網址就是你的公開頁，可以放在社群自我介紹或直接傳給品牌。</span>
            </p>
          </div>
        ) : (
          <h2 ref={headingRef} tabIndex={-1} className="text-xl font-bold text-ink outline-none">{TITLES[step]}</h2>
        )}

        {step === "handle" && (
          <>
            <p className="text-sm text-muted">這是你的公開頁網址，網址裡的 c 代表創作者（creator）。品牌會從這裡看到你的作品和報價。審核通過後就不能修改。</p>
            <Field label="公開頁網址" mark="required" error={fe.handle} hint="小寫英文、數字、底線和點，3–30 字">
              {(c) => (
                <div className="flex items-center gap-1">
                  <span className="shrink-0 text-sm text-muted" aria-hidden="true">{prefix}</span>
                  <input
                    {...c} value={handle} autoComplete="off" autoCapitalize="none" spellCheck={false} className={input}
                    onChange={(e) => { setHandle(e.target.value.toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 30)); setLocal({}); }}
                  />
                </div>
              )}
            </Field>
          </>
        )}

        {step === "name" && (
          <Field label="顯示名稱" mark="required" error={fe.displayName} hint="會顯示在你的公開頁和品牌的搜尋結果">
            {(c) => <input {...c} value={displayName} maxLength={40} autoComplete="name" className={input} onChange={(e) => { setDisplayName(e.target.value); setLocal({}); }} />}
          </Field>
        )}

        {step === "platforms" && (
          <>
            <p className="text-sm text-muted">至少選一個。填好帳號後點下面的連結，確認開到的是你的帳號。我們審核時會打開它看看。</p>
            <PlatformFields value={platforms} onChange={(v) => { setPlatforms(v); setLocal({}); }} errors={fe} />
          </>
        )}

        {step === "about" && (
          <>
            <Field label="地區" mark="required" error={fe.region}>
              {(c) => (
                <select {...c} value={region} className={input} onChange={(e) => { setRegion(e.target.value); setLocal({}); }}>
                  <option value="" disabled>請選擇</option>
                  {REGIONS.map((r) => <option key={r} value={r}>{r}</option>)}
                </select>
              )}
            </Field>
            <CategoryPicker name="categories" initial={categories} error={fe.categories} onChange={(s) => { setCategories(s); setLocal({}); }} />
          </>
        )}

        {step === "rates" && (
          <fieldset className="space-y-5">
            <legend className="text-sm text-muted">勾選你願意接的合作形式並填價格，至少一種。報價會顯示在你的頁面（登入的人才看得到），之後隨時可以改。</legend>
            <label className="flex min-h-11 cursor-pointer items-center gap-3 rounded-input border border-line-strong p-3 text-ink">
              <input type="checkbox" checked={negotiable} onChange={(e) => { setNegotiable(e.target.checked); setLocal({}); }} className="h-5 w-5 shrink-0 accent-primary" />
              <span><span className="font-bold">報價待議</span><span className="block text-xs text-muted">先不公開價格，跟品牌個別談。一樣要勾選想接的合作形式。</span></span>
            </label>
            {[...PLATFORMS.filter((p) => platforms.some((x) => x.platform === p.id)).map((p) => p.id), null].map((pid) => (
              <div key={pid ?? "any"} className="space-y-2">
                <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
                  {pid ? <><PlatformIcon platform={pid} size={18} />{PLATFORMS.find((p) => p.id === pid)!.label.zh}</> : "不分平台"}
                </h3>
                {RATE_ITEMS.filter((r) => r.platform === pid).map((r) => {
                  const t = r.type;
                  const on = offered.includes(t);
                  return (
                    <div key={t} className={`rounded-input border p-3 transition-colors duration-150 ${on ? "border-ink bg-subtle" : "border-line-strong"}`}>
                      <label className="flex min-h-11 cursor-pointer items-center gap-3 text-ink">
                        <input type="checkbox" checked={on} onChange={() => toggleType(t)} className="h-5 w-5 shrink-0 accent-primary" />
                        <span><span className="font-bold">{r.label}</span>{r.hint && r.platform && <span className="block text-xs text-muted">{r.hint}</span>}</span>
                      </label>
                      {on && !negotiable && (
                        <div className="mt-2 pl-8">
                          <Field label="價格（NT$）" mark="required" error={fe[`price:${t}`]} hint={r.platform === null ? r.hint : undefined}>
                            {(c) => (
                              <input
                                {...c} value={prices[t] ?? ""} inputMode="numeric" placeholder="例如 4500" className={input}
                                onChange={(e) => { setPrices((p) => ({ ...p, [t]: e.target.value })); setLocal({}); }}
                              />
                            )}
                          </Field>
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            ))}
            <ErrorText message={fe.rates} />
          </fieldset>
        )}

        <ErrorText message={state.formError} />
        <button disabled={busy} className={`${btn.primary} w-full`}>
          {step === "handle" ? (checking ? "確認中…" : "領取") : step === LAST ? (pending ? "送出中…" : "送出審核") : "下一步"}
        </button>
      </form>
    </>
  );
}
