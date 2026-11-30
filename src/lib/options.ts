// 品類尚未決定：選項集中在這裡，修改不需要寫 migration（資料庫只檢查數量與長度）
export const INDUSTRIES = [
  "美妝保養", "食品飲料", "服飾配件", "3C 家電", "母嬰親子", "寵物", "居家生活", "旅遊住宿", "餐廳", "其他",
] as const;

export const CATEGORIES = [
  "美妝", "保養", "美食", "旅遊", "寵物", "3C", "親子", "穿搭", "居家", "運動", "生活",
] as const;

export const REGIONS = [
  "基隆市", "台北市", "新北市", "桃園市", "新竹市", "新竹縣", "苗栗縣", "台中市", "彰化縣", "南投縣",
  "雲林縣", "嘉義市", "嘉義縣", "台南市", "高雄市", "屏東縣", "宜蘭縣", "花蓮縣", "台東縣", "澎湖縣",
  "金門縣", "連江縣", "海外",
] as const;

// 想接的合作、受眾年齡：白名單只在 UI 端強制（資料庫只檢查數量與長度）
export const COLLAB_TYPES = ["IG 貼文", "Reels", "限時動態", "YouTube 影片", "YouTube 置入", "Shorts", "Threads 貼文", "抖音短影音", "產品互惠"] as const;
export const AUDIENCE_AGES = ["13-17", "18-24", "25-34", "35-44", "45+"] as const;
