"use client";
import { useSearchParams } from "next/navigation";
import { Notice } from "@/components/ui/Notice";
import { isYoutubeResult, YT_RESULT_MESSAGE } from "@/lib/youtube/verify";

/** YouTube 授權回來後（/creator/me?youtube=<結果>）顯示的結果。 */
export function YoutubeResultNotice() {
  const r = useSearchParams().get("youtube");
  if (!isYoutubeResult(r)) return null;
  return <Notice tone={r === "ok" ? "success" : r === "cancelled" ? "info" : "warning"}>{YT_RESULT_MESSAGE[r]}</Notice>;
}
