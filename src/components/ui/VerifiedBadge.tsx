import { BadgeCheck } from "lucide-react";
import { T } from "@/components/i18n/T";

/** 已驗證：至少一個平台確認是本人的帳號（自我介紹的驗證碼，或平台官方授權）。 */
export function VerifiedBadge({ compact }: { compact?: boolean }) {
  if (compact) {
    return (
      <span className="inline-flex shrink-0 text-success" title="已驗證">
        <BadgeCheck size={16} strokeWidth={1.75} aria-hidden="true" /><span className="sr-only"><T zh="（已驗證）" en=" (verified)" /></span>
      </span>
    );
  }
  return (
    <span className="inline-flex items-center gap-1 rounded-btn bg-success-soft px-2.5 py-1 text-xs font-bold text-success">
      <BadgeCheck size={14} strokeWidth={1.75} aria-hidden="true" /><T zh="已驗證" en="Verified" />
    </span>
  );
}
