import { AtSign, Music2 } from "lucide-react";
import type { PlatformId } from "@/lib/platforms";
import { InstagramIcon } from "./InstagramIcon";

/** 平台的單色線條圖示（顏色跟著文字）。不用各平台的官方標誌，只是好辨認的簡單圖形。 */
export function PlatformIcon({ platform, size = 20 }: { platform: PlatformId; size?: number }) {
  if (platform === "instagram") return <InstagramIcon size={size} />;
  if (platform === "threads") return <AtSign size={size} strokeWidth={1.75} aria-hidden="true" />;
  if (platform === "tiktok") return <Music2 size={size} strokeWidth={1.75} aria-hidden="true" />;
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <rect x="2.5" y="5" width="19" height="14" rx="4" />
      <path d="m10 9.5 4.5 2.5-4.5 2.5z" />
    </svg>
  );
}
