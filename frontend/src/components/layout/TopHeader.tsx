import { Settings } from 'lucide-react';
import { Link } from 'react-router-dom';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';
import { LanguageSwitcher } from '../ui/LanguageSwitcher';

export function TopHeader() {
  const { t } = useI18n();
  const { workspace } = useAuth();

  return (
    <header className="sticky top-0 z-20 border-b border-[var(--tms-border)] bg-[var(--tms-surface)]/95 backdrop-blur">
      <div className="mx-auto flex h-14 max-w-[480px] items-center justify-between gap-2 px-4">
        <div className="min-w-0">
          <div className="flex items-center gap-2">
            <span className="truncate text-base font-semibold text-[var(--tms-text)]">
              {workspace?.name ?? t('app.name')}
            </span>
            <span className="shrink-0 rounded-full bg-[var(--tms-surface-muted)] px-2 py-0.5 text-[11px] font-medium text-[var(--tms-text-muted)]">
              {t('app.mockBadge')}
            </span>
          </div>
        </div>
        <div className="flex items-center gap-1.5">
          <LanguageSwitcher />
          <Link
            to="/settings"
            aria-label={t('nav.settings')}
            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg border border-[var(--tms-border)] bg-[var(--tms-surface)] text-[var(--tms-text)] hover:bg-[var(--tms-surface-muted)]"
          >
            <Settings className="h-5 w-5" aria-hidden="true" />
          </Link>
        </div>
      </div>
    </header>
  );
}
