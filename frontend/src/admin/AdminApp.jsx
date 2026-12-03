import React, { useState, useEffect } from 'react';
import { initialProducts, initialUsers, initialPOs, initialExpenses, initialInvoices } from './data';
import { Sidebar, TopHeader, ROUTES, routesFor } from './layout';
import { Toast } from './ui';
import DashboardPage from './pages/DashboardPage';
import UsersPage from './pages/UsersPage';
import ProductsPage from './pages/ProductsPage';
import ProcurementPage from './pages/ProcurementPage';
import FinancePage from './pages/FinancePage';
import ReportsPage from './pages/ReportsPage';
import SettingsPage from './pages/SettingsPage';
import AdminFinanceChat from '../chatbot/AdminFinanceChat';

// "#procurement?po=PO-2041" -> { route: 'procurement', params: { po: 'PO-2041' } }  (used by chatbot action buttons)
const parseHash = (allowed) => {
  const [name, query = ''] = window.location.hash.slice(1).split('?');
  const ok = allowed.includes(name);                                   // a tab the role may not open falls back to its first allowed tab
  return { route: ok ? name : allowed[0], params: ok ? Object.fromEntries(new URLSearchParams(query)) : {} };
};
const fmtDate = (iso) =>
  new Date(iso + 'T00:00:00').toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });

// Props (all optional; without them it runs as the demo owner):
//   role         'admin' | 'manager'   (anything else = no access screen). Comes from the login, e.g. user_profiles.role
//   user         { name, email, role } shown in the header
//   getToken()   returns the logged-in user's access token (or a promise of it); sent to the chatbot backend
//   onSignOut()  called by the Sign out menu item and when the chatbot reports an expired session (HTTP 401)
export default function AdminApp({ role = 'admin', user, getToken, onSignOut }) {
  const allowed = routesFor(role);
  const [loc, setLoc] = useState(() => parseHash(allowed));
  const { route, params } = loc;
  const [isCollapsed, setIsCollapsed] = useState(() => {
    try { return localStorage.getItem('aura_admin_sidebar_collapsed') === 'true'; } catch { return false; }
  });
  const [isMobileOpen, setIsMobileOpen] = useState(false);
  const [toast, setToast] = useState(null);

  const [products, setProducts] = useState(initialProducts);
  const [users, setUsers] = useState(initialUsers);
  const [pos, setPOs] = useState(initialPOs);
  const [expenses, setExpenses] = useState(initialExpenses);
  const [invoices, setInvoices] = useState(initialInvoices);

  useEffect(() => {
    const onHash = () => setLoc(parseHash(allowed));
    window.addEventListener('hashchange', onHash);
    return () => window.removeEventListener('hashchange', onHash);
  }, [role]);
  useEffect(() => {
    try { localStorage.setItem('aura_admin_sidebar_collapsed', isCollapsed); } catch { /* storage unavailable */ }
  }, [isCollapsed]);
  useEffect(() => {
    if (!toast) return undefined;
    const t = setTimeout(() => setToast(null), 3500);
    return () => clearTimeout(t);
  }, [toast]);

  const notify = (message, type = 'success') => setToast({ message, type });
  const navigate = (id, p = {}) => {
    if (!allowed.includes(id)) return;                       // UX guard; real access is enforced by the server
    const q = new URLSearchParams(p).toString();
    window.location.hash = id + (q ? `?${q}` : '');
    setLoc({ route: id, params: p });
  };

  const saveUser = (v, oldEmail) => {
    if (oldEmail) {
      setUsers((us) => us.map((u) => (u.email === oldEmail ? { ...u, ...v } : u)));
      notify(`User ${v.name} updated`);
    } else if (users.some((u) => u.email.toLowerCase() === v.email.toLowerCase())) {
      notify('A user with that email already exists', 'error');
    } else {
      setUsers((us) => [...us, { ...v, status: 'Active', lastLogin: 'Never' }]);
      notify(`User ${v.name} added`);
    }
  };
  const toggleUser = (email) => {
    setUsers((us) => us.map((u) => (u.email === email ? { ...u, status: u.status === 'Active' ? 'Inactive' : 'Active' } : u)));
    notify('User status updated');
  };

  const saveProduct = (v, oldSku) => {
    const p = { ...v, price: Number(v.price), stock: Number(v.stock), reorder: Number(v.reorder) };
    if (oldSku) {
      setProducts((ps) => ps.map((x) => (x.sku === oldSku ? { ...x, ...p } : x)));
      notify(`Product ${p.name} updated`);
    } else if (products.some((x) => x.sku.toLowerCase() === p.sku.toLowerCase())) {
      notify('That SKU already exists', 'error');
    } else {
      setProducts((ps) => [{ ...p, active: true }, ...ps]);
      notify(`Product ${p.name} added`);
    }
  };
  const toggleProduct = (sku) => {
    setProducts((ps) => ps.map((p) => (p.sku === sku ? { ...p, active: !p.active } : p)));
    notify('Product status updated');
  };

  const setPOStatus = (id, status) => {
    setPOs((ps) => ps.map((p) => (p.id === id ? { ...p, status } : p)));
    notify(`Purchase order ${id} marked as ${status}`);
  };
  const markPaid = (id) => {
    setInvoices((is) => is.map((i) => (i.id === id ? { ...i, status: 'Paid' } : i)));
    notify(`Invoice ${id} marked as paid`);
  };
  const addExpense = (v) => {
    setExpenses((es) => [{ name: v.name, category: v.category, amount: Number(v.amount), date: fmtDate(v.date) }, ...es]);
    notify('Expense added');
  };

  const signOut = onSignOut || (() => notify('Signed out (prototype session)'));
  const me = user || { name: 'Rohan Mehta', email: 'owner@aurastore.in', role };

  if (!allowed.length) {                                      // e.g. role 'buyer', or role not loaded
    return (
      <div className="min-h-screen bg-slate-50 flex items-center justify-center p-6">
        <div className="bg-white rounded-xl border border-slate-200 shadow-xs p-8 max-w-md text-center">
          <h1 className="text-xl font-bold text-slate-900">No access to this console</h1>
          <p className="text-sm text-slate-500 mt-2">Your account (role: {String(role)}) is not allowed to open the owner console. Ask the store owner to change your role.</p>
          <button onClick={signOut} className="mt-6 bg-blue-600 hover:bg-blue-700 text-white px-4 py-2 rounded-lg text-sm font-medium">Sign out</button>
        </div>
      </div>
    );
  }

  const procurementSpend = pos.filter((p) => p.status !== 'Cancelled').reduce((s, p) => s + p.amount, 0);

  const pages = {
    dashboard: <DashboardPage products={products} pos={pos} invoices={invoices} onNavigate={navigate} />,
    users: <UsersPage users={users} onToggleStatus={toggleUser} onSaveUser={saveUser} />,
    products: <ProductsPage products={products} onSaveProduct={saveProduct} onToggleProduct={toggleProduct} />,
    procurement: <ProcurementPage pos={pos} onSetPOStatus={setPOStatus} highlight={params.po} />,
    finance: <FinancePage initialTab={params.tab} expenses={expenses} invoices={invoices} procurementSpend={procurementSpend} onMarkPaid={markPaid} onAddExpense={addExpense} />,
    reports: <ReportsPage products={products} pos={pos} />,
    settings: <SettingsPage onSaved={() => notify('Settings saved')} />,
  };

  return (
    <div className="min-h-screen bg-slate-50 flex">
      <Sidebar route={route} onNavigate={navigate} allowed={allowed} isCollapsed={isCollapsed} setIsCollapsed={setIsCollapsed}
        isMobileOpen={isMobileOpen} setIsMobileOpen={setIsMobileOpen} />
      <div className={`flex-1 min-w-0 flex flex-col transition-all duration-300 ${isCollapsed ? 'md:pl-20' : 'md:pl-64'}`}>
        <TopHeader route={route} setIsMobileOpen={setIsMobileOpen} onSignOut={signOut} user={me} />
        <main className="flex-1 p-4 md:p-8 max-w-7xl w-full mx-auto"><React.Fragment key={route + JSON.stringify(params)}>{pages[route]}</React.Fragment></main>
      </div>
      <Toast toast={toast} onClose={() => setToast(null)} />
      <AdminFinanceChat onNavigateTab={navigate} role={role} getToken={getToken} onSessionExpired={signOut} />
    </div>
  );
}
