import { AlertCircle } from 'lucide-react';
import { useI18n } from '../../hooks/useI18n';
import { mapBackendError } from '../../i18n/errorCodes';

export function ErrorBanner({
  errorCode,
  onRetry,
}: {
  errorCode: string;
  onRetry?: () => void;
}) {
  const { language, t } = useI18n();

  return (
    <div
      role="alert"
      className="rounded-xl border border-red-200 bg-[var(--tms-danger-bg)] p-4 text-sm text-[var(--tms-danger)]"
    >
      <div className="flex items-start gap-2.5">
        <AlertCircle className="mt-0.5 h-5 w-5 shrink-0" aria-hidden="true" />
        <div className="min-w-0 flex-1 space-y-2">
          <p className="font-semibold">{t('states.errorTitle')}</p>
          <p>{mapBackendError(errorCode, language)}</p>
          {onRetry ? (
            <button
              type="button"
              onClick={onRetry}
              className="inline-flex min-h-[44px] items-center rounded-lg border border-red-300 bg-white px-3 text-xs font-semibold text-[var(--tms-danger)] hover:bg-red-50"
            >
              {t('states.retry')}
            </button>
          ) : null}
        </div>
      </div>
    </div>
  );
}
