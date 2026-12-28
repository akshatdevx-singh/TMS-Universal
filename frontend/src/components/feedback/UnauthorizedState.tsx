import { ShieldAlert } from 'lucide-react';
import { useI18n } from '../../hooks/useI18n';

export function UnauthorizedState() {
  const { t } = useI18n();

  return (
    <div
      role="alert"
      className="flex flex-col items-center justify-center rounded-xl border border-amber-200 bg-[var(--tms-warning-bg)] p-6 text-center"
    >
      <ShieldAlert className="mb-2 h-8 w-8 text-[var(--tms-warning)]" aria-hidden="true" />
      <p className="text-sm font-semibold text-[var(--tms-text)]">
        {t('states.unauthorizedTitle')}
      </p>
      <p className="mt-1 text-xs text-[var(--tms-text-muted)]">
        {t('states.unauthorizedDescription')}
      </p>
    </div>
  );
}
