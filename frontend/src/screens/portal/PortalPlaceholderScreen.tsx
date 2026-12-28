import { useParams } from 'react-router-dom';
import { PageContainer } from '../../components/layout/PageContainer';
import { LanguageSwitcher } from '../../components/ui/LanguageSwitcher';
import { useI18n } from '../../hooks/useI18n';

export function PortalPlaceholderScreen() {
  const { token } = useParams<{ token: string }>();
  const { t } = useI18n();

  return (
    <div className="min-h-dvh bg-[var(--tms-bg)]">
      <header className="border-b border-[var(--tms-border)] bg-[var(--tms-surface)]">
        <div className="mx-auto flex h-14 max-w-[480px] items-center justify-between px-4">
          <span className="text-base font-semibold text-[var(--tms-primary)]">
            {t('portal.title')}
          </span>
          <LanguageSwitcher />
        </div>
      </header>
      <main className="mx-auto max-w-[480px]">
        <PageContainer title={t('portal.title')}>
          <div className="space-y-3 rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4">
            <p className="text-sm text-[var(--tms-text)]">{t('portal.placeholderNotice')}</p>
            {token ? (
              <p className="text-xs text-[var(--tms-text-muted)]">
                {t('portal.tokenLabel')}: <code className="font-mono">***</code>
              </p>
            ) : null}
          </div>
        </PageContainer>
      </main>
    </div>
  );
}
