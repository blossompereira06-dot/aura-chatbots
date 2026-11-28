import React from 'react';
import ChatWidget from './ChatWidget';

// Pass getToken={() => supabase.auth.getSession().then(r => r.data.session?.access_token)}
// once the admin dashboard uses real Supabase login. In AURA_DEMO_MODE no token is needed.
export default function AdminFinanceChat({ getToken }) {
  return (
    <ChatWidget
      kind="admin"
      title="Finance Assistant"
      subtitle="Answers from your store data"
      getToken={getToken}
      greeting="Hi! Ask me about profit, expenses, supplier spending or unpaid invoices."
      suggestions={['What is my profit this month?', 'How much did I spend on suppliers?', 'Show expenses by category', 'Who owes me money?']}
    />
  );
}
