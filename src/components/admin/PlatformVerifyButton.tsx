"use client";
import { useState, useTransition } from "react";
import { setPlatformVerifiedAction } from "@/app/admin/actions";
import { ErrorText } from "@/components/ui/ErrorText";
import { btn } from "@/components/ui/styles";
import type { PlatformId } from "@/lib/platforms";

/** 審核列表裡每個平台的「標記已驗證／取消驗證」。在該平台的自我介紹看到驗證碼時按。 */
export function PlatformVerifyButton({ userId, platform, verified }: { userId: string; platform: PlatformId; verified: boolean }) {
  const [pending, start] = useTransition();
  const [error, setError] = useState<string | null>(null);
  return (
    <span className="inline-flex flex-col">
      <button
        type="button" disabled={pending} className={`${btn.ghost} h-9 px-3 text-xs`}
        onClick={() => start(async () => {
          const res = await setPlatformVerifiedAction(userId, platform, !verified);
          setError(res.ok ? null : res.error);
        })}
      >
        {pending ? "處理中…" : verified ? "取消驗證" : "看到驗證碼，標記已驗證"}
      </button>
      <ErrorText message={error} />
    </span>
  );
}
