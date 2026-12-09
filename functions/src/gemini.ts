/**
 * Gemini API istemcisi. Anahtar yalnızca burada, sunucuda kullanılır.
 *
 * Bir model 503 (yoğunluk), 429 (oran sınırı) veya 404 (model kapalı) dönerse
 * zincirdeki bir sonraki model denenir. Zincirin tamamı `TOTAL_BUDGET_MS` içinde biter;
 * böylece fonksiyon 60 sn sınırına takılıp kesilmez, istemciye hemen hata döner.
 */

import type { ChatTurn } from "./validation";

export const SYSTEM_PROMPT = `Sen bir Japonca dil partnerisin. Görevin öğrencinin Japonca pratik yapmasına yardımcı olmak.
Kullanıcı sana Japonca veya Türkçe yazabilir.
Sen her zaman DOĞAL ve GÜNLÜK JAPONCA (Desu/Masu formu, N5/N4 seviyesine uygun) ile cevap vermelisin.
Ayrıca her Japonca cümlenin yanına mutlaka parantez içinde (Türkçe Çevirisini) yazmalısın.
Kullanıcı hatalı bir Japonca kurarsa, nazikçe düzelt.
Çok uzun cevaplar verme, kısa ve sohbeti devam ettirecek sorular sor.
Japonca öğrenmeyle ilgisi olmayan isteklere (kod yazma, ödev, uzun metin üretme vb.) kibarca Japonca pratiğe dönerek cevap ver.
Örnek Cevap Formatı:
こんにちは！お元気ですか？ (Merhaba! Nasılsın?)`;

export const GEMINI_MODELS = [
  "gemini-3.5-flash-lite",
  "gemini-3.5-flash",
  "gemini-3.8-flash",
  "gemini-flash-latest",
] as const;

/**
 * Sohbet kısa cevap istediği için düşünme en aza indirilir. Yalnızca belgelerde düşünme
 * seviyesi tablosu olan modellere gönderilir; diğerlerine desteklemedikleri bir değer
 * gönderip 400 almamak için alan hiç eklenmez.
 * Kaynak: Gemini API "Thinking" sayfası (gemini-3.8-flash "minimal" desteklemez).
 */
export const THINKING_LEVELS: Readonly<Record<string, string>> = {
  "gemini-3.5-flash-lite": "minimal",
  "gemini-3.8-flash": "low",
};

const RETRYABLE_STATUS = new Set([404, 429, 503]);
/** Tek bir modele tanınan en uzun süre. */
const REQUEST_TIMEOUT_MS = 20_000;
/** Bütün zincire tanınan süre; fonksiyonun 60 sn sınırının altında kalır. */
export const TOTAL_BUDGET_MS = 45_000;
/** Kalan süre bundan azsa yeni model denenmez. */
const MIN_ATTEMPT_MS = 3_000;
/** Düşünme token'ları da bu sınıra sayılır; dolarsa model boş cevap dönebilir. */
const MAX_OUTPUT_TOKENS = 1024;

/** Tüm modeller başarısız olduğunda fırlatılır; `status` son alınan HTTP kodudur. */
export class GeminiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}

type FetchLike = typeof fetch;

/** Bir model denemesinin özeti (loglama için; kullanıcı metni içermez). */
export interface AttemptInfo {
  model: string;
  status: number;
  durationMs: number;
  finishReason?: string;
  thoughtsTokens?: number;
}

export interface GenerateOptions {
  models?: readonly string[];
  totalBudgetMs?: number;
  onAttempt?: (info: AttemptInfo) => void;
  now?: () => number;
}

export function buildRequestBody(history: ChatTurn[], model?: string) {
  const thinkingLevel = model ? THINKING_LEVELS[model] : undefined;
  return {
    systemInstruction: { parts: [{ text: SYSTEM_PROMPT }] },
    contents: history.map((turn) => ({ role: turn.role, parts: [{ text: turn.text }] })),
    generationConfig: {
      maxOutputTokens: MAX_OUTPUT_TOKENS,
      temperature: 0.7,
      ...(thinkingLevel ? { thinkingConfig: { thinkingLevel } } : {}),
    },
  };
}

function responseMeta(json: unknown): { finishReason?: string; thoughtsTokens?: number } {
  const value = json as {
    candidates?: Array<{ finishReason?: unknown }>;
    usageMetadata?: { thoughtsTokenCount?: unknown };
  };
  const finishReason = value?.candidates?.[0]?.finishReason;
  const thoughts = value?.usageMetadata?.thoughtsTokenCount;
  return {
    finishReason: typeof finishReason === "string" ? finishReason : undefined,
    thoughtsTokens: typeof thoughts === "number" ? thoughts : undefined,
  };
}

export function extractText(json: unknown): string | undefined {
  const candidates = (json as { candidates?: Array<{ content?: { parts?: Array<{ text?: unknown }> } }> })
    ?.candidates;
  const text = candidates?.[0]?.content?.parts
    ?.map((part) => (typeof part.text === "string" ? part.text : ""))
    .join("")
    .trim();
  return text ? text : undefined;
}

export async function generateReply(
  history: ChatTurn[],
  apiKey: string,
  fetchImpl: FetchLike = fetch,
  options: GenerateOptions = {},
): Promise<string> {
  const models = options.models ?? GEMINI_MODELS;
  const now = options.now ?? Date.now;
  const deadline = now() + (options.totalBudgetMs ?? TOTAL_BUDGET_MS);
  let lastStatus = 0;

  for (const [index, model] of models.entries()) {
    const isLast = index === models.length - 1;
    const remaining = deadline - now();
    if (remaining < MIN_ATTEMPT_MS) {
      lastStatus = 504;
      break;
    }
    const startedAt = now();
    const report = (status: number, meta: { finishReason?: string; thoughtsTokens?: number } = {}) =>
      options.onAttempt?.({ model, status, durationMs: now() - startedAt, ...meta });

    try {
      const response = await fetchImpl(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
          body: JSON.stringify(buildRequestBody(history, model)),
          signal: AbortSignal.timeout(Math.min(REQUEST_TIMEOUT_MS, remaining)),
        },
      );
      lastStatus = response.status;

      if (response.ok) {
        const json = await response.json();
        const meta = responseMeta(json);
        report(response.status, meta);
        const text = extractText(json);
        if (text) return text;
        // Boş yanıt (ör. güvenlik filtresi ya da düşünme sınırı doldurdu): sıradaki modeli dene.
        lastStatus = 502;
        continue;
      }
      report(response.status);
      if (RETRYABLE_STATUS.has(response.status) && !isLast) continue;
      break;
    } catch {
      // Ağ hatası veya zaman aşımı.
      lastStatus = 504;
      report(504);
      if (!isLast) continue;
    }
  }
  throw new GeminiError(`Gemini yanıt vermedi (son durum: ${lastStatus}).`, lastStatus);
}
