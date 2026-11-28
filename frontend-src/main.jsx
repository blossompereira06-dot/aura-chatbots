import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App.jsx';
import AdminApp from './admin/AdminApp.jsx';
import './index.css';

// Open the admin dashboard with  /aura-erp/?admin   (add #products etc. to jump to a page)
const isAdmin = new URLSearchParams(window.location.search).has('admin');

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>{isAdmin ? <AdminApp /> : <App />}</React.StrictMode>,
);
