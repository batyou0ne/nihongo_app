import { strict as assert } from "node:assert";
import { describe, it } from "node:test";

import {
  buildRequestBody,
  extractText,
  GeminiError,
  generateReply,
  SYSTEM_PROMPT,
  THINKING_LEVELS,
} from "../src/gemini";
import { DAILY_LIMITS, decideQuota, isProEntitlement, utcDay } from "../src/quota";
import { LIMITS, parseChatRequest, ValidationError } from "../src/validation";

describe("parseChatRequest", () => {
  it("geçerli geçmişi kabul eder ve metni kırpar", () => {
    const turns = parseChatRequest({
      history: [
        { role: "user", text: " こんにちは " },
        { role: "model", text: "こんにちは！" },
        { role: "user", text: "げんきです" },
      ],
    });
    assert.equal(turns.length, 3);
    assert.equal(turns[0].text, "こんにちは");
  });

  const invalid: Array<[string, unknown]> = [
    ["null gövde", null],
    ["geçmiş yok", {}],
    ["boş geçmiş", { history: [] }],
    ["yanlış rol", { history: [{ role: "system", text: "x" }] }],
    ["boş metin", { history: [{ role: "user", text: "  " }] }],
    ["son tur model", { history: [{ role: "user", text: "a" }, { role: "model", text: "b" }] }],
    ["çok uzun metin", { history: [{ role: "user", text: "a".repeat(LIMITS.maxTextLength + 1) }] }],
    [
      "çok fazla tur",
      { history: Array.from({ length: LIMITS.maxTurns + 1 }, () => ({ role: "user", text: "a" })) },
    ],
  ];
  for (const [name, data] of invalid) {
    it(`reddeder: ${name}`, () => {
      assert.throws(() => parseChatRequest(data), ValidationError);
    });
  }
});

describe("decideQuota", () => {
  const today = "2026-12-07";

  it("ilk mesaja izin verir", () => {
    assert.deepEqual(decideQuota(undefined, today, 3), { allowed: true, nextCount: 1, remaining: 2, limit: 3 });
  });

  it("limit dolunca reddeder", () => {
    const decision = decideQuota({ day: today, count: 3 }, today, 3);
    assert.equal(decision.allowed, false);
    assert.equal(decision.remaining, 0);
  });

  it("gün değişince sayacı sıfırlar", () => {
    assert.equal(decideQuota({ day: "2026-12-06", count: 3 }, today, 3).allowed, true);
  });

  it("utcDay UTC'ye göre gün döner", () => {
    assert.equal(utcDay(new Date("2026-12-07T23:30:00-03:00")), "2026-12-08");
  });

  it("ücretsiz limit iOS FreeTierLimits ile aynı", () => {
    assert.equal(DAILY_LIMITS.free, 3);
  });
});

describe("isProEntitlement", () => {
  const now = new Date("2026-12-07T12:00:00Z");
  const ts = (iso: string) => ({ toDate: () => new Date(iso) });

  it("doküman yoksa Pro değil", () => assert.equal(isProEntitlement(undefined, now), false));
  it("isPro true ve süresi dolmamışsa Pro", () =>
    assert.equal(isProEntitlement({ isPro: true, expiresAt: ts("2027-01-01T00:00:00Z") }, now), true));
  it("süresi dolmuşsa Pro değil", () =>
    assert.equal(isProEntitlement({ isPro: true, expiresAt: ts("2026-12-01T00:00:00Z") }, now), false));
  it("isPro string ise Pro değil", () => assert.equal(isProEntitlement({ isPro: "true" }, now), false));
});

describe("gemini", () => {
  const history = [{ role: "user" as const, text: "こんにちは" }];
  const ok = (text: string) =>
    new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text }] } }] }), { status: 200 });

  it("sistem talimatı sunucuda eklenir", () => {
    const body = buildRequestBody(history);
    assert.equal(body.systemInstruction.parts[0].text, SYSTEM_PROMPT);
    assert.equal(body.contents[0].role, "user");
  });

  it("parçalı yanıtı birleştirir", () => {
    assert.equal(extractText({ candidates: [{ content: { parts: [{ text: "a" }, { text: "b" }] } }] }), "ab");
    assert.equal(extractText({}), undefined);
  });

  it("anahtarı URL'de değil başlıkta gönderir", async () => {
    let seenUrl = "";
    let seenKey: string | null = null;
    const fakeFetch = (async (url: string, init: RequestInit) => {
      seenUrl = url;
      seenKey = new Headers(init.headers).get("x-goog-api-key");
      return ok("はい");
    }) as typeof fetch;
    assert.equal(await generateReply(history, "SECRET", fakeFetch, { models: ["m1"] }), "はい");
    assert.ok(!seenUrl.includes("SECRET"));
    assert.equal(seenKey, "SECRET");
  });

  it("503 alınca sıradaki modele geçer", async () => {
    const calls: string[] = [];
    const fakeFetch = (async (url: string) => {
      calls.push(url);
      return calls.length === 1 ? new Response("{}", { status: 503 }) : ok("ok");
    }) as typeof fetch;
    assert.equal(await generateReply(history, "k", fakeFetch, { models: ["m1", "m2"] }), "ok");
    assert.equal(calls.length, 2);
  });

  it("400 alınca diğer modelleri denemeden hata verir", async () => {
    let count = 0;
    const fakeFetch = (async () => {
      count += 1;
      return new Response("{}", { status: 400 });
    }) as typeof fetch;
    await assert.rejects(generateReply(history, "k", fakeFetch, { models: ["m1", "m2"] }), (error: unknown) => {
      return error instanceof GeminiError && error.status === 400;
    });
    assert.equal(count, 1);
  });

  it("düşünme seviyesi yalnızca tablodaki modellere gönderilir", () => {
    const lite = buildRequestBody(history, "gemini-3.5-flash-lite").generationConfig as Record<string, unknown>;
    assert.deepEqual(lite.thinkingConfig, { thinkingLevel: THINKING_LEVELS["gemini-3.5-flash-lite"] });
    const unknown = buildRequestBody(history, "gemini-flash-latest").generationConfig as Record<string, unknown>;
    assert.equal(unknown.thinkingConfig, undefined);
    assert.notEqual(THINKING_LEVELS["gemini-3.8-flash"], "minimal"); // 3.8-flash minimal desteklemiyor
  });

  it("toplam süre dolunca sıradaki modeli denemez", async () => {
    let clock = 0;
    let count = 0;
    const fakeFetch = (async () => {
      count += 1;
      clock += 30_000; // her deneme 30 sn sürmüş gibi
      return new Response("{}", { status: 503 });
    }) as typeof fetch;
    await assert.rejects(
      generateReply(history, "k", fakeFetch, { models: ["m1", "m2", "m3"], totalBudgetMs: 45_000, now: () => clock }),
      (error: unknown) => error instanceof GeminiError && error.status === 504,
    );
    assert.equal(count, 2);
  });

  it("her denemeyi metin içermeden raporlar", async () => {
    const seen: unknown[] = [];
    const fakeFetch = (async () =>
      new Response(
        JSON.stringify({
          candidates: [{ content: { parts: [{ text: "はい" }] }, finishReason: "STOP" }],
          usageMetadata: { thoughtsTokenCount: 12 },
        }),
        { status: 200 },
      )) as typeof fetch;
    await generateReply(history, "k", fakeFetch, { models: ["m1"], onAttempt: (info) => seen.push(info) });
    assert.equal(seen.length, 1);
    const info = seen[0] as Record<string, unknown>;
    assert.equal(info.model, "m1");
    assert.equal(info.finishReason, "STOP");
    assert.equal(info.thoughtsTokens, 12);
    assert.ok(!JSON.stringify(info).includes("はい"));
  });
});
