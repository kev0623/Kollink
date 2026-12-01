import type { Metadata } from "next";
import Link from "next/link";
import { Check } from "lucide-react";
import { T } from "@/components/i18n/T";
import { ClosingCta, CTA, PageHero, type Cta } from "@/components/site/MarketingParts";
import { btn, textLink } from "@/components/ui/styles";
import { formatTwd } from "@/lib/format";
import type { L } from "@/lib/lang";
import { PAYMENT_MAX_TWD } from "@/lib/payments/limits";
import { SITE_NAME, TERMS_PAGE } from "@/lib/site";

export const metadata: Metadata = {
  title: "收費",
  description: `${SITE_NAME} 品牌不抽成，創作者合作完成後由平台抽 10%。前 50 位註冊的創作者一年免抽成，前 30 位入駐的品牌一年內合作的創作者也免抽成。`,
  alternates: { canonical: "/pricing" },
};

// 收費方式：品牌不抽、創作者抽 10%，加上早鳥免抽成名額。
// 注意：服務條款（/terms）、首頁 FAQ、給品牌／給創作者頁目前仍寫「不收平台手續費」，撥款程式也還沒扣抽成；開始收費前要一起改。
const CREATOR_RATE = "10%";
const EARLY_CREATORS = 50;
const EARLY_BRANDS = 30;

const PLANS: { name: L; price: string; unit: L; items: L[]; cta: Cta }[] = [
  {
    name: { zh: "品牌", en: "Brands" },
    price: "0%",
    unit: { zh: "不抽成", en: "no commission" },
    items: [
      { zh: "瀏覽與搜尋創作者", en: "Browse and search creators" }, { zh: "刊登招募、收報名", en: "Post briefs and receive applications" },
      { zh: "站內訊息", en: "Messaging" }, { zh: "款項保管與交稿審核", en: "Held payments and delivery approval" },
      { zh: "合作完成後的評價", en: "Reviews after each collaboration" },
    ],
    cta: CTA.brandSignup,
  },
  {
    name: { zh: "創作者", en: "Creators" },
    price: CREATOR_RATE,
    unit: { zh: "合作完成後從撥款扣除", en: "deducted from each payout" },
    items: [
      { zh: "公開頁（作品、報價、評價）", en: "Public page (work, rates, reviews)" }, { zh: "報名招募、接受邀請", en: "Apply to briefs and accept invitations" },
      { zh: "站內訊息", en: "Messaging" }, { zh: "沒有合作就不收費", en: "Nothing to pay unless you get paid" }, { zh: "收入紀錄", en: "Earnings history" },
    ],
    cta: CTA.creatorSignup,
  },
];

const EARLY: { who: L; title: L; body: L }[] = [
  {
    who: { zh: "創作者（KOL）", en: "Creators (KOLs)" },
    title: { zh: `前 ${EARLY_CREATORS} 位註冊，一年免抽成`, en: `First ${EARLY_CREATORS} to sign up: no commission for a year` },
    body: { zh: "註冊後一年內完成的合作案，報價全額撥給你，平台不抽 10%。", en: "For a year after you sign up, you receive the full agreed amount; we don't take the 10%." },
  },
  {
    who: { zh: "品牌", en: "Brands" },
    title: { zh: `前 ${EARLY_BRANDS} 位入駐，合作的創作者免抽成`, en: `First ${EARLY_BRANDS} brands: your creators pay no commission` },
    body: { zh: "入駐後一年內發出的合作案，創作者同樣不被抽成、拿到全額，更容易找到願意合作的人。", en: "For a year after you join, creators on your collaborations keep the full amount, which makes them easier to win over." },
  },
];

const LIMIT = formatTwd(PAYMENT_MAX_TWD);
const NOTES: { q: L; a: L }[] = [
  {
    q: { zh: "品牌實際要付多少？", en: "So what does a brand actually pay?" },
    a: { zh: "就是合作案上寫的金額，品牌不用另外付手續費。", en: "Exactly the amount on the collaboration. Brands pay no extra fee." },
  },
  {
    q: { zh: "創作者的 10% 怎麼算？", en: "How is the creators' 10% calculated?" },
    a: { zh: "以合作案的報價計算，在撥款時直接扣除。例如報價 NT$10,000，撥款 NT$9,000。符合免抽成資格的合作案則全額撥款。", en: "It's 10% of the agreed amount, deducted when we pay you. For example, a NT$10,000 collaboration pays out NT$9,000. Collaborations that qualify for the early-bird offer are paid in full." },
  },
  {
    q: { zh: "怎麼知道自己有沒有拿到免抽成名額？", en: "How do I know if I got an early-bird spot?" },
    a: { zh: `名額依註冊（品牌依入駐）先後順序計算，額滿為止。創作者前 ${EARLY_CREATORS} 位、品牌前 ${EARLY_BRANDS} 位，平台會另外通知取得資格的帳號。`, en: `Spots go in order of sign-up, first come first served: the first ${EARLY_CREATORS} creators and the first ${EARLY_BRANDS} brands. We'll let qualifying accounts know.` },
  },
  {
    q: { zh: "付款方式有哪些？", en: "How can I pay?" },
    a: { zh: `信用卡或 ATM 轉帳（綠界）。單筆超過 ${LIMIT} 的合作案無法線上付款，請聯絡平台安排線下匯款。`, en: `Credit card or ATM transfer (ECPay). Collaborations over ${LIMIT} can't be paid online; contact us to arrange a bank transfer.` },
  },
  {
    q: { zh: "創作者收款要付轉帳手續費嗎？", en: "Do creators pay a transfer fee?" },
    a: { zh: "不用。平台以銀行轉帳撥款，除了 10% 抽成之外不再扣其他費用。", en: "No. We pay by bank transfer and deduct nothing beyond the 10% commission." },
  },
];

export default function PricingPage() {
  return (
    <>
      <PageHero
        title={{ zh: "品牌不抽成，創作者抽 10%", en: "Free for brands, 10% for creators" }}
        body={{ zh: "註冊、瀏覽創作者、刊登招募都免費。品牌付的就是合作案的報價；合作完成後，平台從創作者的撥款中抽 10%。", en: "Signing up, browsing creators and posting briefs are free. Brands pay the agreed amount; when a collaboration is done, we keep 10% of the creator's payout." }}
        primary={CTA.signup} secondary={CTA.findCreators}
      />
      <section className="mx-auto grid max-w-[1280px] gap-4 px-5 pb-12 md:grid-cols-2 md:gap-6 md:px-16 md:pb-20">
        {PLANS.map((p) => (
          <div key={p.name.zh} className="rounded-card border border-line bg-surface p-6 md:p-8">
            <h2 className="text-lg font-bold text-ink"><T {...p.name} /></h2>
            <p className="mt-3 flex items-baseline gap-2">
              <span className="font-sans text-5xl font-bold tabular-nums text-ink">{p.price}</span>
              <span className="text-sm text-muted"><T {...p.unit} /></span>
            </p>
            <ul className="mt-6 space-y-3">
              {p.items.map((it) => (
                <li key={it.zh} className="flex items-start gap-2 text-sm text-ink">
                  <Check size={16} strokeWidth={2} aria-hidden="true" className="mt-0.5 shrink-0 text-success" /><span><T {...it} /></span>
                </li>
              ))}
            </ul>
            <Link href={p.cta.href} className={`${btn.secondary} mt-8 w-full`}><T {...p.cta.label} /></Link>
          </div>
        ))}
      </section>
      <section aria-labelledby="pricing-early" className="border-t border-line bg-panel">
        <div className="mx-auto max-w-[1280px] px-5 py-12 md:px-16 md:py-16">
          <h2 id="pricing-early" className="font-serif text-2xl font-bold text-ink md:text-[32px]"><T zh="早鳥免抽成" en="Early-bird offer" /></h2>
          <p className="mt-2 text-sm text-muted"><T zh="名額有限，依先後順序，額滿為止。" en="Limited spots, first come first served." /></p>
          <div className="mt-6 grid gap-4 md:grid-cols-2 md:gap-6">
            {EARLY.map((e) => (
              <div key={e.who.zh} className="rounded-card border border-line bg-surface p-6 md:p-8">
                <p className="text-sm font-bold text-primary"><T {...e.who} /></p>
                <h3 className="mt-2 text-xl font-bold text-ink [text-wrap:balance]"><T {...e.title} /></h3>
                <p className="mt-2 text-sm text-muted [text-wrap:pretty]"><T {...e.body} /></p>
              </div>
            ))}
          </div>
        </div>
      </section>
      <section aria-labelledby="pricing-notes" className="border-t border-line">
        <div className="mx-auto grid max-w-[1280px] gap-8 px-5 py-12 md:px-16 md:py-16 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)] lg:gap-16">
          <h2 id="pricing-notes" className="font-serif text-2xl font-bold text-ink md:text-[32px]"><T zh="關於費用" en="About fees" /></h2>
          <dl className="divide-y divide-line border-y border-line">
            {NOTES.map((n) => (
              <div key={n.q.zh} className="py-5">
                <dt className="text-base font-bold text-ink"><T {...n.q} /></dt>
                <dd className="mt-1 text-sm text-muted [text-wrap:pretty]"><T {...n.a} /></dd>
              </div>
            ))}
          </dl>
        </div>
        <p className="mx-auto max-w-[1280px] px-5 pb-12 text-sm text-muted md:px-16">
          <T zh="完整的規則寫在" en="The full rules are in the " /><Link href={TERMS_PAGE} className={`${textLink} mx-1`}><T zh="服務條款" en="Terms of Service" /></Link><T zh="。" en=" (Chinese only)." />
        </p>
      </section>
      <ClosingCta title={{ zh: "早鳥名額還在，先試一個合作", en: "Early-bird spots are still open. Try one collaboration." }} primary={CTA.signup} />
    </>
  );
}
