import { useNavigate } from 'react-router-dom';
import { UnauthorizedState } from '../../components/feedback/UnauthorizedState';
import { PageContainer } from '../../components/layout/PageContainer';
import { LanguageSwitcher } from '../../components/ui/LanguageSwitcher';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';

export function SettingsScreen() {
  const { t } = useI18n();
  const { session, workspace, signInMock, signOutMock } = useAuth();
  const navigate = useNavigate();

  const handleSignOut = async () => {
    await signOutMock();
    navigate('/login', { replace: true });
  };

  return (
    <PageContainer title={t('settings.title')} subtitle={t('settings.subtitle')}>
      <div className="space-y-4">
        <div className="flex items-center justify-between rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4">
          <span className="text-sm font-medium">{t('settings.languageSection')}</span>
          <LanguageSwitcher />
        </div>

        <div className="space-y-3 rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4">
          <p className="text-sm font-medium">{t('settings.roleSection')}</p>
          <p className="text-xs text-[var(--tms-text-muted)]">
            {t('auth.signedInAs')} {session?.user.displayName} (
            {workspace?.role === 'owner' ? t('auth.roleOwner') : t('auth.roleCoOwner')})
          </p>
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => void signInMock('owner')}
              className="min-h-[44px] flex-1 rounded-lg border border-[var(--tms-border)] px-3 text-xs font-semibold"
            >
              {t('auth.roleOwner')}
            </button>
            <button
              type="button"
              onClick={() => void signInMock('co_owner')}
              className="min-h-[44px] flex-1 rounded-lg border border-[var(--tms-border)] px-3 text-xs font-semibold"
            >
              {t('auth.roleCoOwner')}
            </button>
          </div>
        </div>

        {workspace?.role !== 'owner' ? <UnauthorizedState /> : null}

        <p className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface-muted)] p-3 text-xs text-[var(--tms-text-muted)]">
          {t('settings.provisionalNote')}
        </p>

        <button
          type="button"
          onClick={() => void handleSignOut()}
          className="flex min-h-[44px] w-full items-center justify-center rounded-xl border border-red-200 bg-[var(--tms-danger-bg)] px-4 text-sm font-semibold text-[var(--tms-danger)]"
        >
          {t('auth.signOut')}
        </button>
      </div>
    </PageContainer>
  );
}
