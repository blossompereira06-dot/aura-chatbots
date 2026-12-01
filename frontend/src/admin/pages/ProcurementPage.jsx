import React, { useState } from 'react';
import { Clock, IndianRupee, Truck, PackageCheck } from 'lucide-react';
import { Card, PageHead, DataTable, Tag, Btn, Tabs, Kpi, KpiGrid, inr } from '../ui';

export default function ProcurementPage({ pos, onSetPOStatus, highlight }) {
  const [tab, setTab] = useState('Purchase orders');
  const spend = pos.filter((p) => p.status !== 'Cancelled').reduce((s, p) => s + p.amount, 0);
  const pending = pos.filter((p) => p.status === 'Pending').length;
  const received = pos.filter((p) => p.status === 'Received').length;

  // Orders count includes cancelled (as in the original); spending excludes them.
  const suppliers = Object.values(pos.reduce((acc, p) => {
    const s = (acc[p.supplier] ||= { name: p.supplier, orders: 0, spend: 0 });
    s.orders += 1;
    if (p.status !== 'Cancelled') s.spend += p.amount;
    return acc;
  }, {}));

  return (
    <div className="space-y-6">
      <PageHead title="Procurement" sub="Overview. The detailed workflow is handled by Managers." />
      <KpiGrid>
        <Kpi label="Pending POs" value={pending} note="Awaiting approval" icon={Clock} tone="amber" />
        <Kpi label="Procurement Spend" value={inr(spend)} note="Excludes cancelled" icon={IndianRupee} tone="blue" />
        <Kpi label="Active Suppliers" value={suppliers.length} note="Across all orders" icon={Truck} tone="emerald" />
        <Kpi label="Recent Purchases" value={received} note="Received in full" icon={PackageCheck} tone="emerald" />
      </KpiGrid>

      <Tabs list={['Purchase orders', 'Suppliers']} value={tab} onChange={setTab} />

      <Card flush>
        {tab === 'Purchase orders' ? (
          <DataTable
            rowClass={(i) => (highlight && pos[i].id === highlight ? 'bg-blue-50 ring-1 ring-inset ring-blue-200' : '')}
            headers={['PO number', 'Supplier', 'Date', 'Amount', 'Status', 'Actions']}
            rows={pos.map((p) => [
              p.id, p.supplier, p.date, <b key="a" className="text-slate-900">{inr(p.amount)}</b>, <Tag key="s">{p.status}</Tag>,
              p.status === 'Pending'
                ? <span key="x" className="flex gap-2">
                    <Btn onClick={() => onSetPOStatus(p.id, 'Approved')}>Approve</Btn>
                    <Btn variant="danger" onClick={() => onSetPOStatus(p.id, 'Cancelled')}>Cancel</Btn>
                  </span>
                : <span key="x" className="text-slate-400">-</span>,
            ])}
          />
        ) : (
          <DataTable headers={['Supplier', 'Orders', 'Spending']} rows={suppliers.map((s) => [s.name, s.orders, inr(s.spend)])} />
        )}
      </Card>
    </div>
  );
}
