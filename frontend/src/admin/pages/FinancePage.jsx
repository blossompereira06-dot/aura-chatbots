import React, { useState } from 'react';
import { Plus, TrendingUp, TrendingDown, PiggyBank, Landmark, Receipt } from 'lucide-react';
import { Card, PageHead, DataTable, Tag, Btn, Select, Tabs, Kpi, KpiGrid, BarChart, FormModal, inr } from '../ui';
import { REVENUE } from '../data';

const EXPENSE_FIELDS = [
  { name: 'name', label: 'Expense' },
  { name: 'category', label: 'Category', type: 'select', options: ['Fixed', 'Payroll', 'Utilities', 'Operations', 'Marketing'] },
  { name: 'amount', label: 'Amount (₹)', type: 'number' },
  { name: 'date', label: 'Date', type: 'date' },
];

export default function FinancePage({ initialTab, expenses, invoices, procurementSpend, onMarkPaid, onAddExpense }) {
  const [tab, setTab] = useState(['Overview', 'Expenses', 'Invoices'].includes(initialTab) ? initialTab : 'Overview');
  const [modal, setModal] = useState(false);

  const totalExp = expenses.reduce((s, e) => s + e.amount, 0);
  const net = REVENUE - totalExp - procurementSpend / 4;   // same estimate as the original prototype
  const gst = Math.round(REVENUE * 0.05);
  const receivables = invoices.filter((i) => i.status !== 'Paid').reduce((s, i) => s + i.amount, 0);
  const overdue = invoices.filter((i) => i.status === 'Overdue').length;
  const byCategory = Object.entries(expenses.reduce((a, e) => ((a[e.category] = (a[e.category] || 0) + e.amount), a), {}));

  return (
    <div className="space-y-6">
      <PageHead title="Finance" sub="Profit, expenses and receivables.">
        <Select aria-label="Period"><option>This month</option><option>Last month</option><option>This quarter</option></Select>
        <Btn variant="outline">Export</Btn>
      </PageHead>

      <KpiGrid cols={3}>
        <Kpi label="Revenue" value={inr(REVENUE)} note="+6.7% vs last month" icon={TrendingUp} tone="emerald" />
        <Kpi label="Expenses" value={inr(totalExp)} note="+2.3% vs last month" icon={TrendingDown} tone="rose" />
        <Kpi label="Net Profit" value={inr(net)} note="After purchases (estimate)" icon={PiggyBank} tone="blue" />
        <Kpi label="GST Payable" value={inr(gst)} note="Due 20 Oct" icon={Landmark} tone="amber" />
        <Kpi label="Receivables" value={inr(receivables)} note={`${overdue} overdue`} icon={Receipt} tone="rose" />
      </KpiGrid>

      <Tabs list={['Overview', 'Expenses', 'Invoices']} value={tab} onChange={setTab} />

      {tab === 'Overview' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <Card title="Income vs Expenses"
            action={<span className="flex items-center gap-3 text-xs text-slate-500">
              <span className="flex items-center gap-1"><i className="w-2.5 h-2.5 rounded-sm bg-blue-600 inline-block" />Income</span>
              <span className="flex items-center gap-1"><i className="w-2.5 h-2.5 rounded-sm bg-amber-500 inline-block" />Expenses</span></span>}>
            <BarChart a={[70, 75, 68, 82, 90, 85, 95]} b={[55, 60, 58, 64, 66, 63, 70]} labels={['Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct']} />
          </Card>
          <Card title="Expense Breakdown" flush>
            <DataTable headers={['Category', 'Amount']} rows={byCategory.map(([k, v]) => [k, inr(v)])} />
          </Card>
        </div>
      )}

      {tab === 'Expenses' && (
        <Card title="Expenses" flush action={<Btn variant="primary" onClick={() => setModal(true)}><Plus className="w-4 h-4" /> Add Expense</Btn>}>
          <DataTable headers={['Expense', 'Date', 'Category', 'Amount']} rows={expenses.map((e) => [e.name, e.date, e.category, inr(e.amount)])} />
        </Card>
      )}

      {tab === 'Invoices' && (
        <Card title="Customer Invoices" flush>
          <DataTable headers={['Invoice', 'Customer', 'Date', 'Amount', 'Status', 'Actions']}
            rows={invoices.map((i) => [
              i.id, i.customer, i.date, <b key="a" className="text-slate-900">{inr(i.amount)}</b>, <Tag key="s">{i.status}</Tag>,
              i.status !== 'Paid' ? <Btn key="x" onClick={() => onMarkPaid(i.id)}>Mark paid</Btn> : <span key="x" className="text-slate-400">-</span>,
            ])} />
        </Card>
      )}

      {modal && <FormModal title="Add Expense" fields={EXPENSE_FIELDS} initial={{ date: new Date().toISOString().slice(0, 10) }}
        submitLabel="Add expense" onClose={() => setModal(false)} onSubmit={(v) => { onAddExpense(v); setModal(false); }} />}
    </div>
  );
}
