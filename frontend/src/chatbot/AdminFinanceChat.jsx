import React from 'react';
import ChatWidget from './ChatWidget';
import { openAction } from './actionRoutes';

// One floating chat for the owner/admin with a switch between two assistants:
//   Finance            -> /chat/admin    (admin role only)
//   Stock & suppliers  -> /chat/manager  (manager + admin roles; the server decides, not this file)
// onNavigateTab(tab, params): switches the owner-console tab (AdminApp passes its navigate function).
// getToken: with real login pass () => supabase.auth.getSession().then(r => r.data.session?.access_token)
const MODES = [
  {
    id: 'finance', kind: 'admin', label: 'Finance',
    greeting: 'Hi! Ask me about profit, expenses, supplier spending or unpaid invoices.',
    suggestions: ['What is my profit this month?', 'How much did I spend on suppliers?', 'Show expenses by category', 'Who owes me money?'],
  },
  {
    id: 'ops', kind: 'manager', label: 'Stock & suppliers',
    greeting: 'Hi! Ask me about stock levels, low-stock items, restock requests or suppliers.',
    suggestions: ["What's running low?", 'How much Toor Dal do we have?', 'Which restock requests are pending?', 'How is FreshFarm performing?'],
  },
];

// role: 'admin' gets both assistants; 'manager' only gets Stock & suppliers (the finance bot would answer 403 anyway).
// UX only: the backend checks the real role from the login token.
export default function AdminFinanceChat({ getToken, onNavigateTab, role = 'admin', onSessionExpired }) {
  const modes = role === 'admin' ? MODES : MODES.filter((m) => m.kind === 'manager');
  return (
    <ChatWidget
      kind="admin"
      title="AURA Assistant"
      subtitle="Answers from your store data"
      modes={modes}
      onSessionExpired={onSessionExpired}
      getToken={getToken}
      onAction={(a) => openAction(a, { navigateTab: onNavigateTab })}
    />
  );
}
