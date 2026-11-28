import React, { useState } from 'react';
import { Card, PageHead, DataTable, Tag, Btn, Select, Tabs, BarChart, inr } from '../ui';
import { days14, reportProductSales, reportCategorySales, stockStatus } from '../data';

export default function ReportsPage({ products, pos }) {
  const [tab, setTab] = useState('Sales');
  const spendBySupplier = Object.entries(pos.filter((p) => p.status !== 'Cancelled')
    .reduce((a, p) => ((a[p.supplier] = (a[p.supplier] || 0) + p.amount), a), {}));

  return (
    <div className="space-y-6">
      <PageHead title="Reports" sub="Owner-level business reports.">
        <Select aria-label="Period"><option>Last 30 Days</option><option>Last 7 Days</option></Select>
        <Btn variant="outline">Export</Btn>
      </PageHead>
      <Tabs list={['Sales', 'Inventory', 'Procurement']} value={tab} onChange={setTab} />

      {tab === 'Sales' && (
        <>
          <Card title="Daily Sales"><BarChart a={days14} labels={days14.map((_, i) => `${i + 1}`)} /></Card>
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
            <Card title="Product-wise Sales" flush><DataTable headers={['Product', 'Units', 'Sales']} rows={reportProductSales} /></Card>
            <Card title="Category-wise Sales" flush><DataTable headers={['Category', 'Sales']} rows={reportCategorySales} /></Card>
          </div>
        </>
      )}
      {tab === 'Inventory' && (
        <Card title="Current Inventory" flush>
          <DataTable headers={['Product', 'Stock', 'Value', 'Status']}
            rows={products.map((p) => [p.name, p.stock, inr(Math.round(p.stock * p.price * 0.8)), <Tag key="s">{stockStatus(p)}</Tag>])} />
        </Card>
      )}
      {tab === 'Procurement' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <Card title="Purchase History" flush>
            <DataTable headers={['PO', 'Supplier', 'Amount', 'Status']} rows={pos.map((p) => [p.id, p.supplier, inr(p.amount), <Tag key="s">{p.status}</Tag>])} />
          </Card>
          <Card title="Procurement Spending" flush>
            <DataTable headers={['Supplier', 'Spending']} rows={spendBySupplier.map(([s, v]) => [s, inr(v)])} />
          </Card>
        </div>
      )}
    </div>
  );
}
