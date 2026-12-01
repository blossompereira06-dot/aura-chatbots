import React, { useState } from 'react';
import { Card, PageHead, Btn, Input, Select } from '../ui';

const DEFAULTS = {
  shopName: 'Aura Mart', address: '12 Linking Road, Bandra West, Mumbai 400050', phone: '+91 22 4000 1200',
  email: 'hello@aurastore.in', gst: '27ABCDE1234F1Z5', currency: 'INR (₹)',
};
const FIELDS = [['shopName', 'Shop name'], ['address', 'Address'], ['phone', 'Phone'], ['email', 'Email'], ['gst', 'GST / Business ID']];
const label = 'block text-xs font-semibold text-slate-600 uppercase mb-1';

export default function SettingsPage({ onSaved }) {
  const [saved, setSaved] = useState(DEFAULTS);
  const [form, setForm] = useState(DEFAULTS);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  return (
    <div className="space-y-6">
      <PageHead title="Shop Settings" sub="Admin-only configuration." />
      <Card title="Store Profile" className="max-w-2xl">
        <form onSubmit={(e) => { e.preventDefault(); setSaved(form); onSaved(); }} className="space-y-4">
          {FIELDS.map(([k, l]) => (
            <div key={k}><label className={label} htmlFor={k}>{l}</label><Input id={k} className="w-full" value={form[k]} onChange={set(k)} /></div>
          ))}
          <div><label className={label} htmlFor="currency">Currency</label>
            <Select id="currency" className="w-full" value={form.currency} onChange={set('currency')}><option>INR (₹)</option><option>USD ($)</option></Select></div>
          <div className="flex justify-end gap-3 pt-4 border-t border-slate-100">
            <Btn type="button" variant="outline" onClick={() => setForm(saved)}>Cancel</Btn>
            <Btn type="submit" variant="primary">Save Changes</Btn>
          </div>
        </form>
      </Card>
    </div>
  );
}
