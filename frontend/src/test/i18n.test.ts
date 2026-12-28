import { describe, expect, it } from 'vitest';
import en from '../i18n/en.json';
import hi from '../i18n/hi.json';
import { mapBackendError } from '../i18n/errorCodes';

function collectKeys(obj: Record<string, unknown>, prefix = ''): string[] {
  const keys: string[] = [];
  for (const [k, v] of Object.entries(obj)) {
    const path = prefix ? `${prefix}.${k}` : k;
    if (v && typeof v === 'object' && !Array.isArray(v)) {
      keys.push(...collectKeys(v as Record<string, unknown>, path));
    } else {
      keys.push(path);
    }
  }
  return keys.sort();
}

describe('i18n dictionaries', () => {
  it('has identical key sets in English and Simple Hindi dictionaries', () => {
    const enKeys = collectKeys(en as Record<string, unknown>);
    const hiKeys = collectKeys(hi as Record<string, unknown>);
    expect(hiKeys).toEqual(enKeys);
  });

  it('maps known backend SQL error codes in both languages', () => {
    expect(mapBackendError('owner_only', 'en')).toContain('Owner');
    expect(mapBackendError('owner_only', 'hi')).toContain('ओनर');
    expect(mapBackendError('close_water_period_first', 'en')).toContain('water');
    expect(mapBackendError('unknown_code_xyz', 'en')).toBeTruthy();
  });
});
