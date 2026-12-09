/**
 * Kaimon Cloud Functions.
 *
 * `chat`: AI sohbet vekili.
 * - Gemini anahtarı yalnızca sunucuda, Secret Manager'da (`GEMINI_API_KEY`) durur.
 * - App Check zorunlu: yalnızca gerçek Kaimon uygulamasından gelen istekler kabul edilir.
 * - Firebase Auth zorunlu (anonim kullanıcılar dahil).
 * - Günlük kota sunucuda, `aiUsage/{uid}` dokümanında tutulur. Pro durumu istemcinin
 *   yazamadığı `entitlements/{uid}` dokümanından okunur.
 * - Yanıt alınamazsa kotadan düşülen hak geri verilir.
 *
 * `verifyPurchase`: App Store işlemlerini doğrulayıp `entitlements/{uid}`'ye Pro kararını yazar
 * (plan madde 9). Ayrıntı: `entitlement.ts`, `purchase.ts`.
 */

import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { defineSecret } from "firebase-functions/params";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";

import {
  decideEntitlement,
  isProPlan,
  parseVerifyPurchaseRequest,
  PurchaseValidationError,
  shouldKeepExisting,
  toResponse,
  type EntitlementDoc,
} from "./entitlement";
import { GeminiError, generateReply } from "./gemini";
import { verifyTransactions } from "./purchase";
import { DAILY_LIMITS, decideQuota, isProEntitlement, utcDay, type UsageDoc } from "./quota";
import { parseChatRequest, ValidationError } from "./validation";

initializeApp();
const db = getFirestore();

const geminiApiKey = defineSecret("GEMINI_API_KEY");

/** iOS `AIService` ile aynı bölge olmalı. */
export const REGION = "europe-west1";

export const chat = onCall(
  {
    region: REGION,
    secrets: [geminiApiKey],
    enforceAppCheck: true,
    // Aynı App Check jetonunun tekrar kullanılmasını engeller (iOS SDK'da limitedUseToken ile gönderilir).
    consumeAppCheckToken: true,
    timeoutSeconds: 60,
    memory: "256MiB",
    maxInstances: 10,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Oturum açılmamış.");
    }

    let history;
    try {
      history = parseChatRequest(request.data);
    } catch (error) {
      if (error instanceof ValidationError) {
        throw new HttpsError("invalid-argument", error.message);
      }
      throw error;
    }

    const now = new Date();
    const today = utcDay(now);
    const usageRef = db.collection("aiUsage").doc(uid);
    const entitlementRef = db.collection("entitlements").doc(uid);

    // 1. Kotadan bir hak ayır (işlem içinde, eşzamanlı isteklerde sayaç bozulmasın).
    const decision = await db.runTransaction(async (tx) => {
      const [usageSnap, entitlementSnap] = await Promise.all([tx.get(usageRef), tx.get(entitlementRef)]);
      const isPro = isProEntitlement(entitlementSnap.data(), now);
      const limit = isPro ? DAILY_LIMITS.pro : DAILY_LIMITS.free;
      const result = decideQuota(usageSnap.data() as UsageDoc | undefined, today, limit);
      if (result.allowed) {
        tx.set(usageRef, { day: today, count: result.nextCount, updatedAt: now });
      }
      return result;
    });

    if (!decision.allowed) {
      throw new HttpsError("resource-exhausted", "Günlük AI mesaj hakkın doldu.", {
        remaining: 0,
        limit: decision.limit,
      });
    }

    // 2. Gemini'ye sor. Başarısız olursa ayrılan hakkı geri ver.
    try {
      const reply = await generateReply(history, geminiApiKey.value(), fetch, {
        // Hangi modelin ne kadar sürdüğü görülsün diye; mesaj içeriği loglanmaz.
        onAttempt: (info) => logger.info("Gemini denemesi", info),
      });
      return { reply, remaining: decision.remaining, limit: decision.limit };
    } catch (error) {
      await refundQuota(usageRef, today);
      if (error instanceof GeminiError) {
        logger.warn("Gemini başarısız", { uid, status: error.status });
        throw new HttpsError("unavailable", "AI şu anda yanıt veremiyor.", { status: error.status });
      }
      logger.error("chat beklenmeyen hata", { uid, error: String(error) });
      throw new HttpsError("internal", "Beklenmeyen bir hata oluştu.");
    }
  },
);

export const verifyPurchase = onCall(
  {
    region: REGION,
    enforceAppCheck: true,
    timeoutSeconds: 30,
    memory: "256MiB",
    maxInstances: 10,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Oturum açılmamış.");
    }

    let body;
    try {
      body = parseVerifyPurchaseRequest(request.data);
    } catch (error) {
      if (error instanceof PurchaseValidationError) {
        throw new HttpsError("invalid-argument", error.message);
      }
      throw error;
    }

    const now = new Date();
    const transactions = await verifyTransactions(body.signedTransactions);
    const decided = decideEntitlement(transactions, uid, now);

    const ref = db.collection("entitlements").doc(uid);
    const existingSnap = await ref.get();
    const existing = existingSnap.data();
    if (shouldKeepExisting(existing, decided, isProEntitlement(existing, now))) {
      const expiresAt = existing?.expiresAt?.toDate?.() as Date | undefined;
      return {
        isPro: true,
        // İstemci yalnızca bilinen planları çözebilir; elle yazılmış başka bir değer gönderilmez.
        plan: isProPlan(existing?.plan) ? existing.plan : null,
        expiresAt: expiresAt ? expiresAt.toISOString() : null,
      };
    }

    await ref.set(decided satisfies EntitlementDoc);
    logger.info("Hak güncellendi", {
      uid,
      isPro: decided.isPro,
      plan: decided.plan,
      environment: decided.environment,
      received: body.signedTransactions.length,
      verified: transactions.length,
    });
    return toResponse(decided);
  },
);

async function refundQuota(usageRef: FirebaseFirestore.DocumentReference, today: string): Promise<void> {
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(usageRef);
      const usage = snap.data() as UsageDoc | undefined;
      if (usage?.day === today && (usage.count ?? 0) > 0) {
        tx.update(usageRef, { count: (usage.count ?? 0) - 1 });
      }
    });
  } catch (error) {
    logger.error("Kota iadesi başarısız", { error: String(error) });
  }
}
