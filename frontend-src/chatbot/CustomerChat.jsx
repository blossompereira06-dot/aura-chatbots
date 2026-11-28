import React from 'react';
import ChatWidget from './ChatWidget';

// Drop into the B2C web app. getToken should return the customer's Supabase access token (or null if logged out).
export default function CustomerChat({ getToken }) {
  return (
    <ChatWidget
      kind="customer"
      title="Chat with us"
      subtitle="Products, orders & store info"
      getToken={getToken}
      greeting="Hi! I can help you find products, track your order, or answer questions about the store."
      suggestions={['Do you have basmati rice?', 'Where is my order?', 'What are your delivery details?']}
    />
  );
}
