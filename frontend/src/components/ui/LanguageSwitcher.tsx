import { useI18n } from '../../hooks/useI18n';

export function LanguageSwitcher() {
  const { language, toggleLanguage, t } = useI18n();

  return (
    <button
      type="button"
      onClick={toggleLanguage}
      aria-label={t('app.languageLabel')}
      className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg border border-[var(--tms-border)] bg-[var(--tms-surface)] px-3 text-sm font-medium text-[var(--tms-text)] hover:bg-[var(--tms-surface-muted)]"
    >
      {language === 'en' ? 'हिं' : 'EN'}
    </button>
  );
}
