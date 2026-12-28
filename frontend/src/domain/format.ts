import type { AppLanguage } from '../services/types';

/** Display-only INR formatter for backend-supplied amounts. Never used for financial math. */
export function formatINR(amount: number): string {
  return new Intl.NumberFormat('en-IN', {
    style: 'currency',
    currency: 'INR',
    maximumFractionDigits: 2,
  }).format(amount);
}

/** Display-only IST date formatter. */
export function formatDateIST(isoDate: string, language: AppLanguage): string {
  const parsed = new Date(isoDate.includes('T') ? isoDate : `${isoDate}T00:00:00+05:30`);
  if (Number.isNaN(parsed.getTime())) {
    return isoDate;
  }
  return new Intl.DateTimeFormat(language === 'hi' ? 'hi-IN' : 'en-IN', {
    timeZone: 'Asia/Kolkata',
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  }).format(parsed);
}

/** Generates a UUID v4 idempotency key for supported backend RPCs. */
export function createRequestId(): string {
  return crypto.randomUUID();
}
