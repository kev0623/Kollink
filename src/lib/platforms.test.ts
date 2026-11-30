import { describe, expect, it } from "vitest";
import { COLLAB_TYPES } from "./options";
import {
  RATE_ITEMS, normalizePlatformUsername, parsePlatformsForm, platformsPayload, rateTypesFor, validatePlatforms,
} from "./platforms";

describe("平台", () => {
  it("報價項目與 COLLAB_TYPES 相同、順序一致", () => {
    expect(RATE_ITEMS.map((r) => r.type)).toEqual([...COLLAB_TYPES]);
  });
  it("報價項目跟著平台走，產品互惠一定有", () => {
    expect(rateTypesFor([])).toEqual(["產品互惠"]);
    expect(rateTypesFor(["tiktok", "threads"])).toEqual(["Threads 貼文", "抖音短影音", "產品互惠"]);
  });
  it("帳號去掉 @，貼完整網址也能取出帳號", () => {
    expect(normalizePlatformUsername(" @mei.daily ")).toBe("mei.daily");
    expect(normalizePlatformUsername("https://www.instagram.com/mei.daily/")).toBe("mei.daily");
    expect(normalizePlatformUsername("https://www.youtube.com/@MeiTube")).toBe("MeiTube");
    expect(normalizePlatformUsername("https://www.tiktok.com/@mei?lang=zh")).toBe("mei");
  });
  it("各平台的帳號格式", () => {
    expect(validatePlatforms([{ platform: "youtube", username: "ab", followers: "1" }])?.["platform:youtube"]).toBeTruthy();
    expect(validatePlatforms([{ platform: "youtube", username: "Mei-Tube", followers: "1" }])).toBeNull();
    expect(validatePlatforms([{ platform: "tiktok", username: "a", followers: "1" }])?.["platform:tiktok"]).toBeTruthy();
  });
  it("粉絲數可以有千分位", () => {
    expect(validatePlatforms([{ platform: "threads", username: "mei", followers: "1,200" }])).toBeNull();
    expect(platformsPayload([{ platform: "threads", username: "@mei", followers: "1,200" }]))
      .toEqual([{ platform: "threads", username: "mei", follower_count: 1200 }]);
  });
  it("表單：有帳號欄位就算勾選", () => {
    const fd = new FormData();
    fd.set("platform:youtube", "mei");
    fd.set("followers:youtube", "5");
    fd.set("followers:tiktok", "9");
    expect(parsePlatformsForm(fd)).toEqual([{ platform: "youtube", username: "mei", followers: "5" }]);
  });
});
