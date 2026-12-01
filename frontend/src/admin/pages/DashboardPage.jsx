import React from 'react';
import { TrendingUp, ShoppingBag, IndianRupee, Warehouse, AlertTriangle, Clock } from 'lucide-react';
import { Card, Kpi, KpiGrid, PageHead, DataTable, Btn, BarChart, HealthBar, inr } from '../ui';
import { days7, WEEKDAYS, SALES_TOTAL, REVENUE, topSelling, recentActivity, stockStatus } from '../data';

export default function DashboardPage({ products, pos, invoices, onNavigate }) {
  const total = products.length || 1;
  const count = (s) => products.filter((p) => stockStatus(p) === s).length;
  const [inStock, low, out] = [count('In Stock'), count('Low Stock'), count('Out of Stock')];
  const plural = (n) => `${n} ${n === 1 ? 'product' : 'products'}`;
  const pct = (n) => Math.round((n / total) * 100);
  const inventoryValue = products.reduce((s, p) => s + Math.round(p.stock * p.price * 0.8), 0);
  const pendingPOs = pos.filter((p) => p.status === 'Pending').length;
  const overdue = invoices.filter((i) => i.status === 'Overdue').length;

  const now = new Date();
  const hr = now.getHours();
  const greeting = hr < 12 ? 'Good morning' : hr < 17 ? 'Good afternoon' : 'Good evening';
  const time = now.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' });

  const alerts = [
    [`${low + out} products at or below reorder level`, 'products'],
    [`${pendingPOs} purchase order(s) pending approval`, 'procurement'],
    [`${overdue} invoice(s) overdue`, 'finance'],
    ['Payment gateway health check slow (system notice)', 'dashboard'],
  ];

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-xl p-6 border border-slate-200 shadow-xs flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
        <div>
          <h2 className="text-xl font-bold text-slate-900">{greeting}, Rohan</h2>
          <p className="text-sm text-slate-500 mt-1">Here's how Aura Mart is doing across sales, stock and procurement.</p>
        </div>
        <div className="text-xs font-medium bg-slate-100 text-slate-600 px-3 py-1.5 rounded-lg border border-slate-200">Last updated: Today at {time}</div>
      </div>

      <KpiGrid cols={3}>
        <Kpi label="Total Sales" value={inr(SALES_TOTAL)} note="+8.2% vs last week" icon={TrendingUp} tone="emerald" />
        <Kpi label="Total Orders" value="427" note="+4.1% vs last week" icon={ShoppingBag} tone="blue" />
        <Kpi label="Revenue" value={inr(REVENUE)} note="+6.7% vs last week" icon={IndianRupee} tone="emerald" />
        <Kpi label="Inventory Value" value={inr(inventoryValue)} note="Valued at cost" icon={Warehouse} tone="blue" />
        <Kpi label="Low Stock Items" value={low + out} note={`${out} out of stock`} icon={AlertTriangle} tone="rose" />
        <Kpi label="Pending Procurement" value={pendingPOs} note="Awaiting approval" icon={Clock} tone="amber" />
      </KpiGrid>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2">
          <Card title="Sales Overview (Last 7 Days)" action={<span className="text-xs text-blue-600 font-semibold bg-blue-50 px-2.5 py-1 rounded-md">Demo data</span>}>
            <BarChart a={days7} labels={WEEKDAYS} />
          </Card>
        </div>
        <Card>
          <h3 className="font-bold text-slate-900 text-base mb-1">Inventory Health</h3>
          <p className="text-xs text-slate-500">Products by stock level</p>
          <div className="space-y-4 mt-6">
            <HealthBar label="Healthy stock" count={plural(inStock)} pct={pct(inStock)} color="bg-emerald-500" />
            <HealthBar label="Low stock" count={plural(low)} pct={pct(low)} color="bg-amber-500" />
            <HealthBar label="Out of stock" count={plural(out)} pct={pct(out)} color="bg-rose-500" />
          </div>
        </Card>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <Card title="Top Selling Products" flush>
          <DataTable headers={['Product', 'Units', 'Sales']} rows={topSelling} />
        </Card>
        <Card title="Alerts" flush>
          <div className="divide-y divide-slate-100">
            {alerts.map(([text, page]) => (
              <div key={text} className="flex justify-between items-center gap-3 px-6 py-3.5">
                <span className="flex items-center gap-2 text-sm text-slate-700">
                  <AlertTriangle className="w-4 h-4 text-amber-500 flex-shrink-0" />{text}
                </span>
                <Btn onClick={() => onNavigate(page)}>Review</Btn>
              </div>
            ))}
          </div>
        </Card>
      </div>

      <Card title="Recent Activity" flush>
        <DataTable headers={['Activity', 'By', 'When']} rows={recentActivity} />
      </Card>
    </div>
  );
}
