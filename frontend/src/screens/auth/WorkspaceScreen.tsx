import { Link } from 'react-router-dom';
import { PageContainer } from '../../components/layout/PageContainer';
import { TopHeader } from '../../components/layout/TopHeader';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';

export function WorkspaceScreen() {
  const { t } = useI18n();
  const { workspace } = useAuth();

  return (
    <div className="min-h-dvh bg-[var(--tms-bg)]">
      <TopHeader />
      <main className="mx-auto max-w-[480px]">
        <PageContainer title={t('workspace.title')} subtitle={t('workspace.subtitle')}>
          <div className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4">
            <p className="text-xs font-medium text-[var(--tms-text-muted)]">
              {t('workspace.current')}
            </p>
            <p className="mt-1 text-base font-semibold text-[var(--tms-text)]">
              {workspace?.name ?? '—'}
            </p>
            <Link
              to="/home"
              className="mt-4 inline-flex min-h-[44px] w-full items-center justify-center rounded-xl bg-[var(--tms-primary)] px-4 text-sm font-semibold text-[var(--tms-primary-fg)]"
            >
              {t('workspace.openHome')}
            </Link>
          </div>
        </PageContainer>
      </main>
    </div>
  );
}
