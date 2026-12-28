import { Building2, Home, IndianRupee, Users } from 'lucide-react';
import { NavLink } from 'react-router-dom';
import { useI18n } from '../../hooks/useI18n';

const NAV_ITEMS = [
  { to: '/home', labelKey: 'nav.home', Icon: Home },
  { to: '/properties', labelKey: 'nav.properties', Icon: Building2 },
  { to: '/tenants', labelKey: 'nav.tenants', Icon: Users },
  { to: '/money', labelKey: 'nav.money', Icon: IndianRupee },
] as const;

export function BottomNav() {
  const { t } = useI18n();

  return (
    <nav
      aria-label="Primary"
      className="tms-safe-bottom fixed inset-x-0 bottom-0 z-20 border-t border-[var(--tms-border)] bg-[var(--tms-surface)]"
    >
      <div className="mx-auto grid max-w-[480px] grid-cols-4">
        {NAV_ITEMS.map(({ to, labelKey, Icon }) => (
          <NavLink
            key={to}
            to={to}
            className={({ isActive }) =>
              [
                'flex min-h-[56px] flex-col items-center justify-center gap-1 px-1 py-1.5 text-xs font-medium transition-colors',
                isActive
                  ? 'text-[var(--tms-primary)]'
                  : 'text-[var(--tms-text-muted)] hover:text-[var(--tms-text)]',
              ].join(' ')
            }
          >
            {({ isActive }) => (
              <>
                <Icon className="h-5 w-5" aria-hidden="true" strokeWidth={isActive ? 2.4 : 1.9} />
                <span>{t(labelKey)}</span>
              </>
            )}
          </NavLink>
        ))}
      </div>
    </nav>
  );
}
