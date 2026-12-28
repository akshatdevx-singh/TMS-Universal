import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import en from '../../i18n/en.json';
import hi from '../../i18n/hi.json';
import type { AppLanguage } from '../../services/types';
import { I18nContext } from './contexts';

type Dictionary = typeof en;

const DICTIONARIES: Record<AppLanguage, Dictionary> = { en, hi };
const STORAGE_KEY = 'tms.language';

function resolveKey(dict: Dictionary, path: string): string {
  const parts = path.split('.');
  let current: unknown = dict;
  for (const part of parts) {
    if (current && typeof current === 'object' && part in current) {
      current = (current as Record<string, unknown>)[part];
    } else {
      return path;
    }
  }
  return typeof current === 'string' ? current : path;
}

function getInitialLanguage(initial?: AppLanguage): AppLanguage {
  if (initial) return initial;
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved === 'en' || saved === 'hi') return saved;
  } catch {
    // Ignore storage errors in restricted contexts
  }
  return 'en';
}

export function I18nProvider({
  children,
  initialLanguage,
}: {
  children: ReactNode;
  initialLanguage?: AppLanguage;
}) {
  const [language, setLanguageState] = useState<AppLanguage>(() =>
    getInitialLanguage(initialLanguage),
  );

  useEffect(() => {
    try {
      window.localStorage.setItem(STORAGE_KEY, language);
    } catch {
      // Ignore storage errors
    }
    document.documentElement.lang = language;
  }, [language]);

  const setLanguage = useCallback((lang: AppLanguage) => {
    setLanguageState(lang);
  }, []);

  const toggleLanguage = useCallback(() => {
    setLanguageState((prev) => (prev === 'en' ? 'hi' : 'en'));
  }, []);

  const t = useCallback(
    (key: string) => resolveKey(DICTIONARIES[language], key),
    [language],
  );

  const value = useMemo(
    () => ({ language, setLanguage, toggleLanguage, t }),
    [language, setLanguage, toggleLanguage, t],
  );

  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}
