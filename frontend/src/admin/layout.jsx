import React, { useEffect, useRef, useState } from 'react';
import {
  LayoutDashboard, Users, Package, ShoppingCart, Wallet, BarChart3, Settings,
  ChevronLeft, ChevronRight, Boxes, Bell, User, LogOut, Menu, ChevronDown, MapPin,
} from 'lucide-react';

// Same structure and classes as the ERP's Sidebar / TopHeader, with the admin's menu.
const GROUPS = [
  { label: 'WORKSPACE', items: [
    { id: 'dashboard', label: 'Dashboard', title: 'Dashboard', icon: LayoutDashboard },
    { id: 'products', label: 'Products & Inventory', title: 'Products & Inventory', icon: Package },
    { id: 'procurement', label: 'Procurement', title: 'Procurement & Purchase Orders', icon: ShoppingCart },
    { id: 'finance', label: 'Finance', title: 'Finance', icon: Wallet },
    { id: 'reports', label: 'Reports', title: 'Reports', icon: BarChart3 },
  ] },
  { label: 'ADMINISTRATION', items: [
    { id: 'users', label: 'Manage Users', title: 'User Management', icon: Users },
    { id: 'settings', label: 'Shop Settings', title: 'Shop Settings', icon: Settings },
  ] },
];
export const ROUTES = GROUPS.flatMap((g) => g.items);

// Which console tabs each role may open. This is UX only: the SERVER and the DATABASE (RLS) enforce the real rules.
// A role not listed here (for example 'buyer') gets no access. Confirm what managers may see with the team.
export const ROLE_ROUTES = {
  admin: ROUTES.map((r) => r.id),
  manager: ['products', 'procurement'],
  // 'staff' (the team's users.role) and anything else: no access
};
export const routesFor = (role) => ROLE_ROUTES[role] || [];
export const ROLE_LABEL = { admin: 'Owner / Admin', manager: 'Manager' };

export function Sidebar({ route, onNavigate, isCollapsed, setIsCollapsed, isMobileOpen, setIsMobileOpen, allowed = ROUTES.map((r) => r.id) }) {
  return (
    <>
      {isMobileOpen && <div className="md:hidden fixed inset-0 z-30 bg-slate-900/50" onClick={() => setIsMobileOpen(false)} />}
      <aside className={`fixed inset-y-0 left-0 z-40 bg-slate-900 text-slate-300 transition-all duration-300 flex flex-col border-r border-slate-800 ${
        isCollapsed ? 'w-20' : 'w-64'} ${isMobileOpen ? 'translate-x-0' : '-translate-x-full md:translate-x-0'}`}>
        <div className="flex items-center justify-between h-16 px-4 border-b border-slate-800">
          <div className="flex items-center gap-3 overflow-hidden">
            <div className="bg-blue-600 text-white p-2 rounded-lg flex-shrink-0"><Boxes className="w-5 h-5" /></div>
            {!isCollapsed && (
              <div className="leading-tight">
                <span className="font-bold text-white tracking-wider text-base block">AURA ADMIN</span>
                <span className="text-xs text-slate-400">Owner Console</span>
              </div>
            )}
          </div>
          <button onClick={() => setIsCollapsed(!isCollapsed)} aria-label="Collapse sidebar"
            className="hidden md:flex text-slate-400 hover:text-white p-1 rounded hover:bg-slate-800">
            {isCollapsed ? <ChevronRight className="w-4 h-4" /> : <ChevronLeft className="w-4 h-4" />}
          </button>
        </div>

        <div className="flex-1 overflow-y-auto py-4 px-3 space-y-6">
          {GROUPS.map((g) => ({ ...g, items: g.items.filter((i) => allowed.includes(i.id)) })).filter((g) => g.items.length).map((g) => (
            <div key={g.label}>
              {!isCollapsed && <p className="px-3 mb-2 text-[11px] font-semibold tracking-wider text-slate-500 uppercase">{g.label}</p>}
              <nav className="space-y-1">
                {g.items.map(({ id, label, icon: Icon }) => (
                  <button key={id} onClick={() => { onNavigate(id); setIsMobileOpen(false); }}
                    title={isCollapsed ? label : undefined} aria-current={route === id ? 'page' : undefined}
                    className={`w-full flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-medium transition-colors ${
                      route === id ? 'bg-blue-600 text-white shadow-sm' : 'text-slate-400 hover:text-white hover:bg-slate-800/60'}`}>
                    <Icon className="w-5 h-5 flex-shrink-0" />
                    {!isCollapsed && <span className="truncate">{label}</span>}
                  </button>
                ))}
              </nav>
            </div>
          ))}
        </div>

        {!isCollapsed && (
          <div className="p-4 border-t border-slate-800 text-xs text-slate-500">
            <p className="font-medium text-slate-400">AURA Intelligent ERP</p>
            <p>Owner console · demo data</p>
          </div>
        )}
      </aside>
    </>
  );
}

export function TopHeader({ route, setIsMobileOpen, onSignOut, user = { name: 'Rohan Mehta', email: 'owner@aurastore.in', role: 'admin' } }) {
  const [open, setOpen] = useState(false);
  const ref = useRef(null);
  useEffect(() => {
    const h = (e) => ref.current && !ref.current.contains(e.target) && setOpen(false);
    document.addEventListener('mousedown', h);
    return () => document.removeEventListener('mousedown', h);
  }, []);
  const title = ROUTES.find((r) => r.id === route)?.title || 'Dashboard';
  const initials = (user.name || '?').split(' ').map((p) => p[0]).join('').slice(0, 2).toUpperCase();

  return (
    <header className="sticky top-0 z-30 bg-white border-b border-slate-200 h-16 px-4 md:px-8 flex items-center justify-between shadow-xs">
      <div className="flex items-center gap-4">
        <button onClick={() => setIsMobileOpen(true)} aria-label="Open menu" className="md:hidden text-slate-600 hover:text-slate-900 p-1 rounded">
          <Menu className="w-6 h-6" />
        </button>
        <h1 className="text-lg font-semibold text-slate-900">{title}</h1>
      </div>

      <div className="flex items-center gap-6">
        <div className="hidden sm:flex items-center gap-2 bg-slate-100 px-3 py-1.5 rounded-lg border border-slate-200 text-xs font-medium text-slate-700">
          <MapPin className="w-3.5 h-3.5 text-blue-600" /><span>Aura Mart</span>
        </div>
        <div className="hidden lg:flex items-center gap-2 text-xs font-medium text-slate-600">
          <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" /><span>Connected</span>
        </div>
        <button aria-label="Notifications" className="relative text-slate-600 hover:text-slate-900 p-1.5 rounded-full hover:bg-slate-100">
          <Bell className="w-5 h-5" /><span className="absolute top-1 right-1 w-2 h-2 bg-rose-500 rounded-full" />
        </button>

        <div className="relative" ref={ref}>
          <button onClick={() => setOpen(!open)} className="flex items-center gap-3 focus:outline-none" aria-haspopup="menu" aria-expanded={open}>
            <div className="w-9 h-9 rounded-full bg-blue-600 text-white font-semibold text-sm flex items-center justify-center shadow-xs">{initials}</div>
            <div className="hidden md:block text-left">
              <span className="text-sm font-medium text-slate-900 block leading-tight">{user.name}</span>
              <span className="text-xs text-slate-500 block">{ROLE_LABEL[user.role] || user.role}</span>
            </div>
            <ChevronDown className="w-4 h-4 text-slate-400 hidden md:block" />
          </button>
          {open && (
            <div role="menu" className="absolute right-0 mt-2 w-56 bg-white rounded-xl shadow-xl border border-slate-200 py-1 z-50">
              <div className="px-4 py-3 border-b border-slate-100">
                <p className="text-sm font-medium text-slate-900">{user.name}</p>
                <p className="text-xs text-slate-500">{user.email}</p>
              </div>
              <button className="w-full flex items-center gap-2 px-4 py-2 text-sm text-slate-700 hover:bg-slate-50"><User className="w-4 h-4 text-slate-400" /> Profile</button>
              <div className="border-t border-slate-100 my-1" />
              <button onClick={() => { setOpen(false); onSignOut(); }}
                className="w-full flex items-center gap-2 px-4 py-2 text-sm text-rose-600 hover:bg-rose-50 font-medium">
                <LogOut className="w-4 h-4 text-rose-500" /> Sign out
              </button>
            </div>
          )}
        </div>
      </div>
    </header>
  );
}
