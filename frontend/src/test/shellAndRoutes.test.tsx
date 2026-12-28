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
  options: {
    role?: WorkspaceRole | null;
    language?: 'en' | 'hi';
    simulateAuthError?: boolean;
    simulateWorkspaceError?: boolean;
  } = {},
) {
  const services = createMockServices({
    ...(options.role !== undefined ? { initialRole: options.role } : {}),
    simulateAuthError: options.simulateAuthError,
    simulateWorkspaceError: options.simulateWorkspaceError,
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
  it('opens unauthenticated by default and redirects /home to /login', async () => {
    renderApp(['/home']);

    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();
  });

  it('supports explicit Mock Owner sign-in and sign-out back to /login', async () => {
    const user = userEvent.setup();
    renderApp(['/home']);

    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Continue as Mock Owner' }));
    expect(await screen.findByRole('heading', { name: 'Home' })).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Settings' }));
    expect(await screen.findByRole('heading', { name: 'Settings' })).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Sign Out' }));
    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();
  });

  it('supports explicit Mock Co-owner sign-in and shows restricted state on Settings', async () => {
    const user = userEvent.setup();
    renderApp(['/login']);

    await user.click(await screen.findByRole('button', { name: 'Continue as Mock Co-Owner' }));
    expect(await screen.findByRole('heading', { name: 'Home' })).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Settings' }));
    expect(await screen.findByText('Access Restricted')).toBeInTheDocument();
  });

  it('handles getSession() and workspace loading failures without unhandled rejections', async () => {
    renderApp(['/home'], { simulateAuthError: true });

    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();
    expect(screen.getByText('You are not authorised to perform this action.')).toBeInTheDocument();
  });

  it('handles workspace loading failure after session check without pretending auth succeeded', async () => {
    renderApp(['/home'], { role: 'owner', simulateWorkspaceError: true });

    expect(
      await screen.findByRole('heading', { name: 'Sign in to TMS Universal' }),
    ).toBeInTheDocument();
    expect(screen.getByText('You are not authorised to perform this action.')).toBeInTheDocument();
  });

  it('renders mobile shell with 4-tab bottom navigation and responsive 480px container', async () => {
    const { container } = renderApp(['/home'], { role: 'owner' });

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

  it('navigates across all four primary tabs with translated enum labels (no raw enums)', async () => {
    const user = userEvent.setup();
    renderApp(['/home'], { role: 'owner' });

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: 'Home' })).toBeInTheDocument();
    });

    await user.click(screen.getByRole('link', { name: 'Properties' }));
    expect(await screen.findByRole('heading', { name: 'Properties' })).toBeInTheDocument();
    expect(await screen.findByText('Room-wise')).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Tenants' }));
    expect(await screen.findByRole('heading', { name: 'Tenants' })).toBeInTheDocument();
    expect(await screen.findByText('Simple Hindi')).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Money' }));
    expect(await screen.findByRole('heading', { name: 'Billing & Money' })).toBeInTheDocument();
    expect(await screen.findByText('Partial')).toBeInTheDocument();
    expect(screen.getByText('Overdue')).toBeInTheDocument();
  });

  it('switches language between English and Simple Hindi at runtime', async () => {
    const user = userEvent.setup();
    renderApp(['/home'], { role: 'owner' });

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: 'Home' })).toBeInTheDocument();
    });

    await user.click(screen.getByRole('button', { name: 'Language' }));
    expect(screen.getByRole('heading', { name: 'होम' })).toBeInTheDocument();
    expect(window.localStorage.getItem('tms.language')).toBe('hi');
  });

  it('renders tenant portal placeholder without landlord bottom navigation', async () => {
    renderApp(['/portal/demo-token']);

    expect(await screen.findByRole('heading', { name: 'Tenant Portal' })).toBeInTheDocument();
    expect(screen.queryByRole('navigation', { name: 'Primary' })).not.toBeInTheDocument();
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
