import { strict as assert } from "node:assert";
import { describe, it } from "node:test";

import {
  appAccountTokenFor,
  BUNDLE_ID,
  decideEntitlement,
  parseVerifyPurchaseRequest,
  PurchaseValidationError,
  shouldKeepExisting,
  toResponse,
  type VerifiedTransaction,
} from "../src/entitlement";

const uid = "test-uid-123";
const now = new Date("2026-12-09T12:00:00Z");
const day = 24 * 60 * 60 * 1000;

function tx(overrides: Partial<VerifiedTransaction> = {}): VerifiedTransaction {
  return {
    bundleId: BUNDLE_ID,
    productId: "com.batuhankeskn0.kaimon.pro.monthly",
    originalTransactionId: "1000",
    appAccountToken: appAccountTokenFor(uid),
    expiresDate: now.getTime() + 10 * day,
    environment: "Sandbox",
    ...overrides,
  };
}

describe("appAccountTokenFor", () => {
  // iOS `PurchaseAccountToken` testleriyle aynı vektörler.
  it("sabit test vektörleri", () => {
    assert.equal(appAccountTokenFor("test-uid-123"), "418efce5-5b47-8e24-bf97-24492bd12878");
    assert.equal(appAccountTokenFor("abc"), "88384178-e8bc-865f-bf78-977e91de1541");
  });
  it("sürüm 8 ve RFC varyantı", () => {
    const token = appAccountTokenFor("herhangi");
    assert.match(token, /^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  });
});

describe("decideEntitlement", () => {
  it("geçerli abonelik Pro verir", () => {
    const doc = decideEntitlement([tx()], uid, now);
    assert.equal(doc.isPro, true);
    assert.equal(doc.plan, "monthly");
    assert.equal(doc.expiresAt?.getTime(), now.getTime() + 10 * day);
  });
  it("işlem yoksa Pro değil", () => {
    const doc = decideEntitlement([], uid, now);
    assert.equal(doc.isPro, false);
    assert.equal(doc.expiresAt, null);
  });
  const rejected: Array<[string, Partial<VerifiedTransaction>]> = [
    ["başka hesaba bağlı", { appAccountToken: appAccountTokenFor("baska-uid") }],
    ["hesap token'ı yok", { appAccountToken: undefined }],
    ["Xcode ortamı", { environment: "Xcode" }],
    ["LocalTesting ortamı", { environment: "LocalTesting" }],
    ["başka uygulama", { bundleId: "com.example.other" }],
    ["bilinmeyen ürün", { productId: "com.example.coins" }],
    ["iade edilmiş", { revocationDate: now.getTime() - day }],
    ["süresi dolmuş", { expiresDate: now.getTime() - 1 }],
    ["abonelikte bitiş yok", { expiresDate: undefined }],
  ];
  for (const [name, overrides] of rejected) {
    it(`reddeder: ${name}`, () => assert.equal(decideEntitlement([tx(overrides)], uid, now).isPro, false));
  }
  it("token büyük harfle gelse de eşleşir", () => {
    const doc = decideEntitlement([tx({ appAccountToken: appAccountTokenFor(uid).toUpperCase() })], uid, now);
    assert.equal(doc.isPro, true);
  });
  it("kaldırılan ömür boyu ürünü kabul edilmez", () => {
    const lifetime = tx({ productId: "com.batuhankeskn0.kaimon.pro.lifetime", expiresDate: undefined });
    assert.equal(decideEntitlement([lifetime], uid, now).isPro, false);
  });
  it("bitişi olmayan abonelik işlemi kabul edilmez", () =>
    assert.equal(decideEntitlement([tx({ expiresDate: undefined })], uid, now).isPro, false));
  it("aboneliklerde en geç biten seçilir", () => {
    const yearly = tx({ productId: "com.batuhankeskn0.kaimon.pro.yearly", expiresDate: now.getTime() + 200 * day });
    const doc = decideEntitlement([tx(), yearly], uid, now);
    assert.equal(doc.plan, "yearly");
  });
  it("yanıt ISO tarih taşır", () => {
    const response = toResponse(decideEntitlement([tx()], uid, now));
    assert.equal(response.expiresAt, new Date(now.getTime() + 10 * day).toISOString());
  });
});

describe("parseVerifyPurchaseRequest", () => {
  it("geçerli isteği kabul eder", () => {
    assert.deepEqual(parseVerifyPurchaseRequest({ signedTransactions: ["a.b.c"] }), { signedTransactions: ["a.b.c"] });
  });
  it("boş dizi kabul edilir (hak yok bildirimi)", () => {
    assert.deepEqual(parseVerifyPurchaseRequest({ signedTransactions: [] }), { signedTransactions: [] });
  });
  const bad: Array<[string, unknown]> = [
    ["gövde yok", null],
    ["dizi değil", { signedTransactions: "a.b.c" }],
    ["fazla işlem", { signedTransactions: Array(11).fill("a.b.c") }],
    ["string değil", { signedTransactions: [42] }],
    ["boş metin", { signedTransactions: [""] }],
    ["çok uzun", { signedTransactions: ["x".repeat(20_001)] }],
  ];
  for (const [name, body] of bad) {
    it(`reddeder: ${name}`, () => assert.throws(() => parseVerifyPurchaseRequest(body), PurchaseValidationError));
  }
});

describe("shouldKeepExisting", () => {
  const notPro = decideEntitlement([], uid, now);
  const pro = decideEntitlement([tx()], uid, now);
  it("elle verilmiş geçerli Pro korunur", () =>
    assert.equal(shouldKeepExisting({ isPro: true, source: undefined }, notPro, true), true));
  it("elle verilmiş ama süresi dolmuş Pro korunmaz", () =>
    assert.equal(shouldKeepExisting({ isPro: true }, notPro, false), false));
  it("işlemlerden gelmiş Pro, işlem kalmayınca kalkar", () =>
    assert.equal(shouldKeepExisting({ isPro: true, source: "client-transactions" }, notPro, true), false));
  it("yeni karar Pro ise her zaman yazılır", () =>
    assert.equal(shouldKeepExisting({ isPro: true }, pro, true), false));
  it("belge yoksa yazılır", () => assert.equal(shouldKeepExisting(undefined, notPro, false), false));
});
