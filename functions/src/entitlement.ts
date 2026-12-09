/**
 * Satın alma doğrulaması — veri ve kontrat (plan madde 9, Faz 1).
 *
 * Akış (Faz 3'te bağlanacak):
 *   1. İstemci, StoreKit'in `Transaction.currentEntitlements` içindeki işlemlerin Apple
 *      imzalı JWS metnini `verifyPurchase` fonksiyonuna gönderir (`VerifyPurchaseRequest`).
 *   2. Sunucu her JWS'yi Apple kök sertifikasıyla doğrular (`SignedDataVerifier`) ve çözülmüş
 *      işlemleri `decideEntitlement`'a verir.
 *   3. Karar yalnızca sunucunun yazabildiği `entitlements/{uid}` belgesine yazılır
 *      (`EntitlementDoc`). AI kotası bu belgeyi okur (`quota.ts › isProEntitlement`).
 *
 * Bu dosya ağ çağrısı yapmaz; yalnızca tipler ve saf karar fonksiyonları içerir.
 * Alan adları platformdan bağımsızdır (Android aynı fonksiyonu kullanabilir).
 */

import { createHash } from "node:crypto";

// MARK: - Ürünler

/** iOS `SubscriptionPlan` ile birebir aynı olmalı. */
export const PRODUCT_PLANS = {
  "com.batuhankeskn0.kaimon.pro.monthly": "monthly",
  "com.batuhankeskn0.kaimon.pro.yearly": "yearly",
  "com.batuhankeskn0.kaimon.pro.lifetime": "lifetime",
} as const;

export type ProPlan = (typeof PRODUCT_PLANS)[keyof typeof PRODUCT_PLANS];

export const BUNDLE_ID = "com.batuhankeskn0.Nihongo-app";

/**
 * Kabul edilen App Store ortamları. Xcode / LocalTesting işlemleri Apple tarafından
 * imzalanmaz; kabul edilirse herkes kendi ürettiği işlemle Pro olabilirdi.
 */
export const ACCEPTED_ENVIRONMENTS = ["Production", "Sandbox"] as const;

// MARK: - İstek / yanıt

export const PURCHASE_LIMITS = {
  /** Bir kullanıcının aynı anda sahip olabileceği geçerli işlem sayısı (3 ürün) için bol bir üst sınır. */
  maxTransactions: 10,
  /** Tek bir JWS'nin en fazla uzunluğu (sertifika zinciri dahil ~5-8 KB). */
  maxJwsLength: 20_000,
} as const;

/** `verifyPurchase` istek gövdesi. */
export interface VerifyPurchaseRequest {
  /** StoreKit `VerificationResult.jwsRepresentation` değerleri. Boş dizi: "hakkım yok" bildirimi. */
  signedTransactions: string[];
}

/** `verifyPurchase` yanıtı. İstemci Pro durumunu bundan (ve StoreKit'ten) belirler. */
export interface VerifyPurchaseResponse {
  isPro: boolean;
  plan: ProPlan | null;
  /** ISO 8601; ömür boyu planda ya da hak yoksa null. */
  expiresAt: string | null;
}

export class PurchaseValidationError extends Error {}

export function parseVerifyPurchaseRequest(data: unknown): VerifyPurchaseRequest {
  if (typeof data !== "object" || data === null) {
    throw new PurchaseValidationError("İstek gövdesi geçersiz.");
  }
  const list = (data as { signedTransactions?: unknown }).signedTransactions;
  if (!Array.isArray(list)) {
    throw new PurchaseValidationError("signedTransactions bir dizi olmalı.");
  }
  if (list.length > PURCHASE_LIMITS.maxTransactions) {
    throw new PurchaseValidationError(`En fazla ${PURCHASE_LIMITS.maxTransactions} işlem gönderilebilir.`);
  }
  for (const item of list) {
    if (typeof item !== "string" || item.length === 0 || item.length > PURCHASE_LIMITS.maxJwsLength) {
      throw new PurchaseValidationError("İşlem metni geçersiz.");
    }
  }
  return { signedTransactions: list as string[] };
}

// MARK: - Hak belgesi

/**
 * `entitlements/{uid}` belgesi. Yalnızca sunucu yazar (Firestore kuralı: istemci okuyamaz/yazamaz).
 * `isPro` ve `expiresAt` alanları kota kodunun mevcut okuma biçimiyle uyumludur.
 */
export interface EntitlementDoc {
  isPro: boolean;
  plan: ProPlan | null;
  /** Bitiş anı; ömür boyu planda null. Firestore'a Timestamp olarak yazılır. */
  expiresAt: Date | null;
  productId: string | null;
  originalTransactionId: string | null;
  environment: string | null;
  /** Kararın kaynağı: şimdilik yalnızca istemcinin gönderdiği imzalı işlemler. */
  source: "client-transactions";
  updatedAt: Date;
}

/** Doğrulanmış (imzası kontrol edilmiş) bir işlemin karar için gereken alanları. */
export interface VerifiedTransaction {
  bundleId?: string;
  productId?: string;
  originalTransactionId?: string;
  appAccountToken?: string;
  /** Milisaniye (epoch). Abonelikte bitiş; ömür boyu üründe yok. */
  expiresDate?: number;
  revocationDate?: number;
  environment?: string;
}

/**
 * Doğrulanmış işlemlerden kullanıcının hakkını hesaplar. Geçersiz sayılanlar:
 * başka uygulamanın işlemi, bilinmeyen ürün, kabul edilmeyen ortam, iade/iptal edilmiş,
 * süresi dolmuş ve **bu hesaba bağlı olmayan** (appAccountToken eşleşmeyen) işlemler.
 * Ömür boyu plan her zaman kazanır; aboneliklerde en geç biten seçilir.
 */
export function decideEntitlement(transactions: VerifiedTransaction[], uid: string, now: Date): EntitlementDoc {
  const expectedToken = appAccountTokenFor(uid);
  let best: { tx: VerifiedTransaction; plan: ProPlan } | undefined;

  for (const tx of transactions) {
    if (tx.bundleId !== BUNDLE_ID) continue;
    const plan = tx.productId ? PRODUCT_PLANS[tx.productId as keyof typeof PRODUCT_PLANS] : undefined;
    if (!plan) continue;
    if (!tx.environment || !(ACCEPTED_ENVIRONMENTS as readonly string[]).includes(tx.environment)) continue;
    if (tx.appAccountToken?.toLowerCase() !== expectedToken) continue;
    if (tx.revocationDate !== undefined) continue;
    if (plan !== "lifetime" && (tx.expiresDate === undefined || tx.expiresDate <= now.getTime())) continue;

    if (!best || isBetter({ tx, plan }, best)) best = { tx, plan };
  }

  if (!best) {
    return {
      isPro: false,
      plan: null,
      expiresAt: null,
      productId: null,
      originalTransactionId: null,
      environment: null,
      source: "client-transactions",
      updatedAt: now,
    };
  }
  return {
    isPro: true,
    plan: best.plan,
    expiresAt: best.plan === "lifetime" || best.tx.expiresDate === undefined ? null : new Date(best.tx.expiresDate),
    productId: best.tx.productId ?? null,
    originalTransactionId: best.tx.originalTransactionId ?? null,
    environment: best.tx.environment ?? null,
    source: "client-transactions",
    updatedAt: now,
  };
}

function isBetter(
  candidate: { tx: VerifiedTransaction; plan: ProPlan },
  current: { tx: VerifiedTransaction; plan: ProPlan },
): boolean {
  if (current.plan === "lifetime") return false;
  if (candidate.plan === "lifetime") return true;
  return (candidate.tx.expiresDate ?? 0) > (current.tx.expiresDate ?? 0);
}

/**
 * Yeni kararı mevcut belgeyle birleştirir. Elle verilmiş (kaynağı `client-transactions`
 * olmayan, ör. test için konsoldan yazılmış) geçerli bir Pro hakkı, istemcinin "işlemim yok"
 * bildirimiyle silinmez. Bu durumda `null` döner: belge değişmez, yanıt mevcut belgeden üretilir.
 */
export function shouldKeepExisting(
  existing: { isPro?: unknown; source?: unknown } | undefined,
  decided: EntitlementDoc,
  existingIsActive: boolean,
): boolean {
  if (decided.isPro || !existing) return false;
  return existing.source !== "client-transactions" && existing.isPro === true && existingIsActive;
}

export function toResponse(doc: EntitlementDoc): VerifyPurchaseResponse {
  return {
    isPro: doc.isPro,
    plan: doc.plan,
    expiresAt: doc.expiresAt ? doc.expiresAt.toISOString() : null,
  };
}

// MARK: - Hesap token'ı

/**
 * Bir Firebase uid'sinden StoreKit `appAccountToken` UUID'si türetir. iOS
 * `PurchaseAccountToken.make(uid:)` aynı sonucu üretmeli (test vektörleri iki tarafta da var).
 *
 * SHA-256("kaimon-account:" + uid) özetinin ilk 16 baytı; RFC 9562 sürüm 8 (özel) ve
 * varyant bitleri ayarlanır. uid'yi açıkça taşımaz ve geri çözülemez.
 */
export function appAccountTokenFor(uid: string): string {
  const bytes = createHash("sha256").update(`kaimon-account:${uid}`, "utf8").digest().subarray(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x80; // sürüm 8
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC varyantı
  const hex = bytes.toString("hex");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
