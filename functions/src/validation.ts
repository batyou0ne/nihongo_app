/**
 * İstemciden gelen sohbet isteğinin doğrulanması.
 *
 * Fonksiyon herkese açık bir LLM vekiline dönüşmesin diye sistem talimatı istemciden
 * alınmaz (sunucuda sabit), geçmiş uzunluğu ve mesaj boyutu sınırlandırılır.
 */

export type ChatRole = "user" | "model";

export interface ChatTurn {
  role: ChatRole;
  text: string;
}

export const LIMITS = {
  /** Gönderilebilecek en fazla tur (kullanıcı + model). Eskiler istemcide kırpılır. */
  maxTurns: 20,
  /** Tek bir mesajın en fazla karakter sayısı. */
  maxTextLength: 1000,
} as const;

export class ValidationError extends Error {}

/**
 * `data.history` alanını doğrular ve temizlenmiş tur listesini döner.
 * Kurallar: dizi olmalı, boş olmamalı, son tur kullanıcıya ait olmalı,
 * her turun rolü `user`/`model`, metni boş olmayan ve sınır içinde bir string olmalı.
 */
export function parseChatRequest(data: unknown): ChatTurn[] {
  if (typeof data !== "object" || data === null) {
    throw new ValidationError("İstek gövdesi geçersiz.");
  }
  const history = (data as { history?: unknown }).history;
  if (!Array.isArray(history) || history.length === 0) {
    throw new ValidationError("Sohbet geçmişi boş olamaz.");
  }
  if (history.length > LIMITS.maxTurns) {
    throw new ValidationError(`Sohbet geçmişi en fazla ${LIMITS.maxTurns} tur olabilir.`);
  }

  const turns = history.map((raw, index): ChatTurn => {
    if (typeof raw !== "object" || raw === null) {
      throw new ValidationError(`${index}. tur geçersiz.`);
    }
    const { role, text } = raw as { role?: unknown; text?: unknown };
    if (role !== "user" && role !== "model") {
      throw new ValidationError(`${index}. turun rolü geçersiz.`);
    }
    if (typeof text !== "string" || text.trim().length === 0) {
      throw new ValidationError(`${index}. turun metni boş.`);
    }
    if (text.length > LIMITS.maxTextLength) {
      throw new ValidationError(`Mesajlar en fazla ${LIMITS.maxTextLength} karakter olabilir.`);
    }
    return { role, text: text.trim() };
  });

  if (turns[turns.length - 1].role !== "user") {
    throw new ValidationError("Son mesaj kullanıcıya ait olmalı.");
  }
  return turns;
}
