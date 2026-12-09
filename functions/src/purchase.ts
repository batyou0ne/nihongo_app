/**
 * App Store işlem imzası doğrulaması (plan madde 9, Faz 3).
 *
 * İstemcinin gönderdiği JWS'ler Apple kök sertifikasıyla (`certs/AppleRootCA-G3.cer`)
 * doğrulanır. Sertifikanın SHA-256 parmak izi:
 *   63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79
 *
 * - Sandbox her zaman denenir.
 * - Production yalnızca `APPLE_APP_ID` (App Store Connect'teki sayısal uygulama kimliği)
 *   tanımlıysa denenir; yoksa Production işlemleri reddedilir. Değer `functions/.env`
 *   dosyasından gelir (ücretli hesapla uygulama oluşturulunca eklenecek).
 * - Xcode / LocalTesting için doğrulayıcı kurulmaz: bu ortamlarda imza kontrolü atlandığı
 *   için kabul edilirse herkes kendi ürettiği işlemle Pro olabilirdi.
 */

import { readFileSync } from "node:fs";
import { join } from "node:path";

import { Environment, SignedDataVerifier, VerificationException } from "@apple/app-store-server-library";
import * as logger from "firebase-functions/logger";

import { BUNDLE_ID, type VerifiedTransaction } from "./entitlement";

let verifiers: SignedDataVerifier[] | undefined;

function getVerifiers(): SignedDataVerifier[] {
  if (verifiers) return verifiers;
  // Derlenmiş dosya `lib/src/` altında çalışır; sertifika `functions/certs/` altında.
  const rootCert = readFileSync(join(__dirname, "..", "..", "certs", "AppleRootCA-G3.cer"));
  const list: SignedDataVerifier[] = [];
  const appAppleId = Number(process.env.APPLE_APP_ID);
  if (Number.isInteger(appAppleId) && appAppleId > 0) {
    list.push(new SignedDataVerifier([rootCert], true, Environment.PRODUCTION, BUNDLE_ID, appAppleId));
  }
  list.push(new SignedDataVerifier([rootCert], true, Environment.SANDBOX, BUNDLE_ID));
  verifiers = list;
  return list;
}

/**
 * Her JWS'yi sırayla Production ve Sandbox doğrulayıcısıyla dener. Doğrulanamayanlar
 * atlanır (loglanır); dönen liste yalnızca Apple imzası geçerli işlemleri içerir.
 */
export async function verifyTransactions(signedTransactions: string[]): Promise<VerifiedTransaction[]> {
  const result: VerifiedTransaction[] = [];
  for (const jws of signedTransactions) {
    let lastStatus: string | undefined;
    for (const verifier of getVerifiers()) {
      try {
        const tx = await verifier.verifyAndDecodeTransaction(jws);
        result.push({
          bundleId: tx.bundleId,
          productId: tx.productId,
          originalTransactionId: tx.originalTransactionId,
          appAccountToken: tx.appAccountToken,
          expiresDate: tx.expiresDate,
          revocationDate: tx.revocationDate,
          environment: typeof tx.environment === "string" ? tx.environment : undefined,
        });
        lastStatus = undefined;
        break;
      } catch (error) {
        lastStatus = error instanceof VerificationException ? String(error.status) : "unknown";
      }
    }
    if (lastStatus !== undefined) {
      // İşlem içeriği loglanmaz; yalnızca neden.
      logger.warn("İşlem doğrulanamadı", { status: lastStatus });
    }
  }
  return result;
}
