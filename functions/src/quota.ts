/**
 * Günlük AI mesaj kotası.
 *
 * Kota `aiUsage/{uid}` dokümanında `{ day: "YYYY-MM-DD", count }` olarak tutulur.
 * Gün UTC'ye göre değişir. Hesaplama saf fonksiyonlarda yapılır (test edilebilir);
 * Firestore işlemi `index.ts` içindedir.
 */

export const DAILY_LIMITS = {
  /** iOS `FreeTierLimits.dailyAIMessages` ile aynı olmalı. */
  free: 3,
  /** Pro kullanıcılar için maliyet koruması amaçlı üst sınır. */
  pro: 100,
} as const;

export interface UsageDoc {
  day?: string;
  count?: number;
}

export interface QuotaDecision {
  allowed: boolean;
  /** İzin verildiyse yazılacak yeni sayaç. */
  nextCount: number;
  /** Bu mesajdan sonra kalan hak. */
  remaining: number;
  limit: number;
}

/** UTC tarihini `YYYY-MM-DD` biçiminde döner. */
export function utcDay(now: Date): string {
  return now.toISOString().slice(0, 10);
}

/** Bir mesaj daha gönderilip gönderilemeyeceğine karar verir. Gün değiştiyse sayaç sıfırdan başlar. */
export function decideQuota(usage: UsageDoc | undefined, today: string, limit: number): QuotaDecision {
  const usedToday = usage?.day === today ? Math.max(0, usage.count ?? 0) : 0;
  if (usedToday >= limit) {
    return { allowed: false, nextCount: usedToday, remaining: 0, limit };
  }
  const nextCount = usedToday + 1;
  return { allowed: true, nextCount, remaining: limit - nextCount, limit };
}

/** Kullanıcının Pro olup olmadığını sunucuya ait `entitlements/{uid}` dokümanından okur. */
export function isProEntitlement(doc: { isPro?: unknown; expiresAt?: unknown } | undefined, now: Date): boolean {
  if (!doc || doc.isPro !== true) return false;
  const expiresAt = doc.expiresAt as { toDate?: () => Date } | undefined;
  if (expiresAt && typeof expiresAt.toDate === "function") {
    return expiresAt.toDate().getTime() > now.getTime();
  }
  // Bitiş tarihi yoksa (ör. elle verilen test hakkı) açık kabul edilir.
  return true;
}
