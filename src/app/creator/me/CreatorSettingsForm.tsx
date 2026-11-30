"use client";
import { useActionState, useEffect, useRef, useState } from "react";
import { Field } from "@/components/forms/Field";
import { CategoryPicker } from "@/components/forms/CategoryPicker";
import { SavedMark, UnsavedBadge } from "@/components/forms/UnsavedBadge";
import { useUnsavedChanges } from "@/components/forms/useUnsavedChanges";
import { LeaveDialog } from "@/components/forms/LeaveDialog";
import { ErrorText } from "@/components/ui/ErrorText";
import { btn, cardPad, input } from "@/components/ui/styles";
import { REGIONS } from "@/lib/options";
import { PlatformFields } from "@/components/forms/PlatformFields";
import type { PlatformEntry } from "@/lib/platforms";
import type { FormState } from "@/lib/auth/account-errors";
import { updateCreatorAction } from "./actions";

type Props = {
  displayName: string; handle: string; platforms: PlatformEntry[];
  region: string | null; categories: string[]; handleEditable: boolean;
};

type Values = { displayName: string; handle: string; platforms: PlatformEntry[]; region: string; categories: string[] };

const snapshot = (v: Values) => JSON.stringify({ ...v, categories: [...v.categories].sort() });

export function CreatorSettingsForm(p: Props) {
  // 受控欄位：伺服器回錯誤時不會被重設；「尚未儲存」也由這裡算
  const [values, setValues] = useState<Values>(() => ({
    displayName: p.displayName, handle: p.handle, platforms: p.platforms, region: p.region ?? "", categories: p.categories,
  }));
  const [saved, setSaved] = useState(() => snapshot(values));
  const [showSaved, setShowSaved] = useState(false);
  const valuesRef = useRef(values);
  useEffect(() => { valuesRef.current = values; }, [values]);
  const [state, action, pending] = useActionState<FormState, FormData>(async (prev, fd) => {
    const submitted = snapshot(valuesRef.current);
    const res = await updateCreatorAction(prev, fd);
    if (res.ok) setSaved(submitted);
    setShowSaved(res.ok === true);
    return res;
  }, {});
  const dirty = snapshot(values) !== saved;
  const leaveGuard = useUnsavedChanges(dirty);
  const fe = state.fieldErrors ?? {};
  const bind = (k: "displayName" | "handle" | "region") => ({
    value: values[k],
    onChange: (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) => {
      setValues((v) => ({ ...v, [k]: e.target.value }));
      setShowSaved(false);
    },
  });
  return (
    <>
      <form action={action} noValidate className={`${cardPad} max-w-2xl space-y-5`}>
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h3 className="text-lg font-bold text-ink">帳號資料</h3>
          <UnsavedBadge show={dirty} />
        </div>
        <Field label="顯示名稱" error={fe.displayName}>
          {(c) => <input {...c} name="displayName" maxLength={40} {...bind("displayName")} className={input} />}
        </Field>
        <Field label="公開頁網址" error={fe.handle} hint={p.handleEditable ? "審核通過後就不能修改" : "審核通過後已固定"}>
          {(c) => (
            <div className="flex items-center gap-1">
              <span className="text-sm text-muted" aria-hidden="true">/c/</span>
              <input {...c} name="handle" readOnly={!p.handleEditable} {...bind("handle")} className={input} />
            </div>
          )}
        </Field>
        <div className="space-y-2">
          <p className="text-sm font-bold text-ink">經營的平台</p>
          <p className="text-xs text-muted">粉絲數自填，品牌可在合作前自行確認。審核通過後新增平台或更換帳號，需要重新審核。</p>
          <PlatformFields
            value={values.platforms} errors={fe}
            onChange={(platforms) => { setValues((v) => ({ ...v, platforms })); setShowSaved(false); }}
          />
        </div>
        <Field label="地區" error={fe.region}>
          {(c) => (
            <select {...c} name="region" {...bind("region")} className={input}>
              <option value="" disabled>請選擇</option>
              {REGIONS.map((r) => <option key={r} value={r}>{r}</option>)}
            </select>
          )}
        </Field>
        <CategoryPicker
          name="categories" initial={p.categories} error={fe.categories}
          onChange={(categories) => { setValues((v) => ({ ...v, categories })); setShowSaved(false); }}
        />
        <ErrorText message={state.formError} />
        {state.notice && <p role="status" className="text-sm text-ink">{state.notice}</p>}
        <div className="flex flex-wrap items-center gap-4">
          <button disabled={pending} className={btn.primary}>{pending ? "儲存中…" : "儲存"}</button>
          <SavedMark show={showSaved && !dirty && state.ok === true && !state.notice} />
        </div>
      </form>
      <LeaveDialog guard={leaveGuard} />
    </>
  );
}
