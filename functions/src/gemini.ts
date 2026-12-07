/**
 * Gemini API istemcisi. Anahtar yalnızca burada, sunucuda kullanılır.
 *
 * Bir model 503 (yoğunluk), 429 (oran sınırı) veya 404 (model kapalı) dönerse
 * zincirdeki bir sonraki model denenir.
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

const RETRYABLE_STATUS = new Set([404, 429, 503]);
const REQUEST_TIMEOUT_MS = 25_000;
const MAX_OUTPUT_TOKENS = 512;

/** Tüm modeller başarısız olduğunda fırlatılır; `status` son alınan HTTP kodudur. */
export class GeminiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}

type FetchLike = typeof fetch;

export function buildRequestBody(history: ChatTurn[]) {
  return {
    systemInstruction: { parts: [{ text: SYSTEM_PROMPT }] },
    contents: history.map((turn) => ({ role: turn.role, parts: [{ text: turn.text }] })),
    generationConfig: { maxOutputTokens: MAX_OUTPUT_TOKENS, temperature: 0.7 },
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
  models: readonly string[] = GEMINI_MODELS,
): Promise<string> {
  const body = JSON.stringify(buildRequestBody(history));
  let lastStatus = 0;

  for (const [index, model] of models.entries()) {
    const isLast = index === models.length - 1;
    try {
      const response = await fetchImpl(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
          body,
          signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
        },
      );
      lastStatus = response.status;

      if (response.ok) {
        const text = extractText(await response.json());
        if (text) return text;
        // Boş yanıt (ör. güvenlik filtresi): sıradaki modeli dene.
        lastStatus = 502;
        continue;
      }
      if (RETRYABLE_STATUS.has(response.status) && !isLast) continue;
      break;
    } catch {
      // Ağ hatası veya zaman aşımı.
      lastStatus = 504;
      if (!isLast) continue;
    }
  }
  throw new GeminiError(`Gemini yanıt vermedi (son durum: ${lastStatus}).`, lastStatus);
}
