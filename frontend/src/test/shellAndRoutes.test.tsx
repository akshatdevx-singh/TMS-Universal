import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it } from 'vitest';
import { AppProviders } from '../app/providers/AppProviders';
import { I18nProvider } from '../app/providers/I18nProvider';
import { AppRoutes } from '../app/router';
import { EmptyState } from '../components/feedback/EmptyState';
import { ErrorBanner } from '../components/feedback/ErrorBanner';
import { LoadingState } from '../components/feedback/LoadingState';
import { UnauthorizedState } from '../components/feedback/UnauthorizedState';
import { createMockServices } from '../services/mock/mockRepositories';
import type { WorkspaceRole } from '../services/types';

function renderApp(
  initialEntries: string[],
  options: { role?: WorkspaceRole | null; language?: 'en' | 'hi' } = {},
) {
  const services = createMockServices({
    initialRole: options.role === undefined ? 'owner' : options.role,
  });

  return render(
    <AppProviders services={services} initialLanguage={options.language ?? 'en'}>
      <MemoryRouter initialEntries={initialEntries}>
        <AppRoutes />
      </MemoryRouter>
    </AppProviders>,
  );
}

describe('AppShell, routing, i18n, and feedback states', () => {
  it('renders mobile shell with 4-tab bottom navigation and responsive 480px container', async () => {
    const { container } = renderApp(['/home']);

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: 'Home' })).toBeInTheDocument();
    });

    const nav = screen.getByRole('navigation', { name: 'Primary' });
    expect(nav).toHaveTextContent('Home');
    expect(nav).toHaveTextContent('Properties');
    expect(nav).toHaveTextContent('Tenants');
    expect(nav).toHaveTextContent('Money');
    expect(container.querySelector('.max-w-\\[480px\\]')).toBeInTheDocument();
  });

  it('navigates across all four primary tabs', async () => {
    const user = userEvent.setup();
    renderApp(['/home']);

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: 'Home' })).toBeInTheDocument();
    });

    await user.click(screen.getByRole('link', { name: 'Properties' }));
    expect(await screen.findByRole('heading', { name: 'Properties' })).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Tenants' }));
    expect(await screen.findByRole('heading', { name: 'Tenants' })).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Money' }));
    expect(await screen.findByRole('heading', { name: 'Billing & Money' })).toBeInTheDocument();
  });

  it('redirects unauthenticated users to /login and allows mock sign-in', async () => {
    const user = userEvent.setup();
    renderApp(['/home'], { role: null });

    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Continue as Mock Owner' }));
    expect(await screen.findByRole('heading', { name: 'Home' })).toBeInTheDocument();
  });

  it('switches language between English and Simple Hindi at runtime', async () => {
    const user = userEvent.setup();
    renderApp(['/home']);

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: 'Home' })).toBeInTheDocument();
    });

    await user.click(screen.getByRole('button', { name: 'Language' }));
    expect(screen.getByRole('heading', { name: 'होम' })).toBeInTheDocument();
    expect(window.localStorage.getItem('tms.language')).toBe('hi');
  });

  it('renders tenant portal placeholder without landlord bottom navigation', async () => {
    renderApp(['/portal/demo-token'], { role: null });

    expect(await screen.findByRole('heading', { name: 'Tenant Portal' })).toBeInTheDocument();
    expect(screen.queryByRole('navigation', { name: 'Primary' })).not.toBeInTheDocument();
  });

  it('shows UnauthorizedState for Co-owner on Settings', async () => {
    renderApp(['/settings'], { role: 'co_owner' });

    expect(await screen.findByText('Access Restricted')).toBeInTheDocument();
  });

  it('renders EmptyState, LoadingState, ErrorBanner, and UnauthorizedState cleanly', () => {
    render(
      <I18nProvider initialLanguage="en">
        <EmptyState />
        <LoadingState rows={2} />
        <ErrorBanner errorCode="owner_only" />
        <UnauthorizedState />
      </I18nProvider>,
    );

    expect(screen.getByText('Nothing here yet')).toBeInTheDocument();
    expect(screen.getByText('Loading...')).toBeInTheDocument();
    expect(screen.getByText('Only the workspace Owner can perform this action.')).toBeInTheDocument();
    expect(screen.getByText('Access Restricted')).toBeInTheDocument();
  });
});
