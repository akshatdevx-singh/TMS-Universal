import { useNavigate } from 'react-router-dom';
import { ErrorBanner } from '../../components/feedback/ErrorBanner';
import { LanguageSwitcher } from '../../components/ui/LanguageSwitcher';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';

export function LoginScreen() {
  const { t } = useI18n();
  const { signInMock, authError, retryAuth } = useAuth();
  const navigate = useNavigate();

  const handleSignIn = async (role: 'owner' | 'co_owner') => {
    await signInMock(role);
    navigate('/home', { replace: true });
  };

  return (
    <div className="min-h-dvh bg-[var(--tms-bg)] px-4 py-8">
      <div className="mx-auto max-w-[480px] space-y-6">
        <div className="flex items-center justify-between">
          <span className="text-lg font-bold text-[var(--tms-primary)]">{t('app.name')}</span>
          <LanguageSwitcher />
        </div>

        {authError ? (
          <ErrorBanner errorCode={authError} onRetry={() => void retryAuth()} />
        ) : null}

        <div className="space-y-4 rounded-2xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-6">
          <h1 className="text-xl font-semibold text-[var(--tms-text)]">{t('auth.loginTitle')}</h1>
          <p className="text-sm text-[var(--tms-text-muted)]">{t('auth.loginSubtitle')}</p>

          <div className="space-y-3 pt-2">
            <button
              type="button"
              onClick={() => void handleSignIn('owner')}
              className="flex min-h-[44px] w-full items-center justify-center rounded-xl bg-[var(--tms-primary)] px-4 text-sm font-semibold text-[var(--tms-primary-fg)] hover:opacity-95"
            >
              {t('auth.signInOwner')}
            </button>
            <button
              type="button"
              onClick={() => void handleSignIn('co_owner')}
              className="flex min-h-[44px] w-full items-center justify-center rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] px-4 text-sm font-semibold text-[var(--tms-text)] hover:bg-[var(--tms-surface-muted)]"
            >
              {t('auth.signInCoOwner')}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
