"use client";
import { ExternalLink } from "lucide-react";
import { Field } from "@/components/forms/Field";
import { ErrorText } from "@/components/ui/ErrorText";
import { PlatformIcon } from "@/components/ui/PlatformIcon";
import { input } from "@/components/ui/styles";
import { PLATFORMS, normalizePlatformUsername, platformDef, type PlatformEntry, type PlatformId } from "@/lib/platforms";

/** 勾選經營的平台，每個平台填帳號與粉絲數。帳號格式正確時出現「在平台上開啟」的連結，讓創作者當場確認沒填錯。
 *  欄位名稱 platform:<id>、followers:<id>（見 parsePlatformsForm）；named=false 時不帶 name（由外層用隱藏欄位送出）。 */
export function PlatformFields({ value, onChange, errors, named = true }: {
  value: PlatformEntry[];
  onChange: (next: PlatformEntry[]) => void;
  errors: Record<string, string>;
  named?: boolean;
}) {
  const entry = (id: PlatformId) => value.find((x) => x.platform === id);
  function toggle(id: PlatformId) {
    if (entry(id)) onChange(value.filter((x) => x.platform !== id));
    else onChange(PLATFORMS.flatMap((p) => p.id === id ? [{ platform: id, username: "", followers: "" }] : value.filter((x) => x.platform === p.id)));
  }
  function set(id: PlatformId, patch: Partial<PlatformEntry>) {
    onChange(value.map((x) => (x.platform === id ? { ...x, ...patch } : x)));
  }

  return (
    <fieldset className="space-y-3">
      <legend className="sr-only">經營的平台</legend>
      {PLATFORMS.map((p) => {
        const e = entry(p.id);
        const name = e ? normalizePlatformUsername(e.username) : "";
        const valid = e !== undefined && platformDef(p.id).re.test(name);
        return (
          <div key={p.id} className={`rounded-input border p-3 transition-colors duration-150 ${e ? "border-ink bg-subtle" : "border-line-strong"}`}>
            <label className="flex min-h-11 cursor-pointer items-center gap-3 font-bold text-ink">
              <input type="checkbox" checked={e !== undefined} onChange={() => toggle(p.id)} className="h-5 w-5 shrink-0 accent-primary" />
              <PlatformIcon platform={p.id} />
              {p.label.zh}
            </label>
            {e && (
              <div className="mt-2 space-y-3 pl-8">
                <Field label={`${p.label.zh} 帳號`} mark="required" error={errors[`platform:${p.id}`]}>
                  {(c) => (
                    <input
                      {...c} name={named ? `platform:${p.id}` : undefined} value={e.username} placeholder={p.placeholder}
                      autoComplete="off" autoCapitalize="none" spellCheck={false} className={input}
                      onChange={(ev) => set(p.id, { username: ev.target.value })}
                    />
                  )}
                </Field>
                {valid && (
                  <a
                    href={p.url(name)} target="_blank" rel="noopener noreferrer"
                    className="flex min-h-14 items-center gap-3 rounded-input border border-line-strong bg-surface px-3 py-2 text-ink transition-colors duration-150 hover:border-ink"
                  >
                    <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-input bg-subtle"><PlatformIcon platform={p.id} size={22} /></span>
                    <span className="min-w-0 flex-1">
                      <span className="block truncate font-bold">@{name}</span>
                      <span className="block text-xs text-muted">點一下在 {p.label.zh} 開啟，確認是你的帳號<span className="sr-only">（另開新分頁）</span></span>
                    </span>
                    <ExternalLink size={16} strokeWidth={1.5} aria-hidden="true" className="shrink-0 text-muted" />
                  </a>
                )}
                <Field label={`${p.label.zh} ${p.id === "youtube" ? "訂閱數" : "粉絲數"}`} mark="required" error={errors[`followers:${p.id}`]}>
                  {(c) => (
                    <input
                      {...c} name={named ? `followers:${p.id}` : undefined} value={e.followers} inputMode="numeric" placeholder="例如 1700" className={input}
                      onChange={(ev) => set(p.id, { followers: ev.target.value })}
                    />
                  )}
                </Field>
              </div>
            )}
          </div>
        );
      })}
      <ErrorText message={errors.platforms} />
    </fieldset>
  );
}
