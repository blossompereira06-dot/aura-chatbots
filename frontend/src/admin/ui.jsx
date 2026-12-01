import React, { useEffect, useRef, useState } from 'react';
import { CheckCircle2, AlertCircle, X } from 'lucide-react';

// Styling mirrors the ERP (slate neutrals, blue-600 accent, bordered rounded-xl cards, uppercase table heads).

export const inr = (n) => (Number(n) < 0 ? '-' : '') + '₹' + Math.abs(Number(n)).toLocaleString('en-IN');

/* ---------- Status pill ---------- */
const TAGS = {
  green: 'bg-emerald-50 text-emerald-700 border border-emerald-200',
  amber: 'bg-amber-50 text-amber-700 border border-amber-200',
  red: 'bg-rose-50 text-rose-700 border border-rose-200',
  blue: 'bg-blue-50 text-blue-700 border border-blue-200',
  grey: 'bg-slate-100 text-slate-600 border border-slate-200',
};
const TAG_TONE = {
  'Low Stock': 'amber', Pending: 'amber', Due: 'amber',
  'Out of Stock': 'red', Cancelled: 'red', Overdue: 'red',
  Inactive: 'grey', Approved: 'blue', Ordered: 'blue',
};
export const Tag = ({ children }) => (
  <span className={`inline-flex px-2.5 py-1 rounded-full text-xs font-semibold ${TAGS[TAG_TONE[children] || 'green']}`}>
    {children}
  </span>
);

/* ---------- Layout ---------- */
export function Card({ title, action, flush = false, className = '', children }) {
  return (
    <div className={`bg-white rounded-xl border border-slate-200 shadow-xs overflow-hidden ${className}`}>
      {title && (
        <div className="px-6 py-4 border-b border-slate-100 flex justify-between items-center gap-3">
          <h3 className="font-bold text-slate-900 text-base">{title}</h3>
          {action}
        </div>
      )}
      <div className={flush ? '' : 'p-6'}>{children}</div>
    </div>
  );
}

const KPI_TONES = {
  blue: 'bg-blue-50 text-blue-600', amber: 'bg-amber-50 text-amber-600',
  rose: 'bg-rose-50 text-rose-600', emerald: 'bg-emerald-50 text-emerald-600',
};
export function Kpi({ label, value, note, icon: Icon, tone = 'blue' }) {
  return (
    <div className="bg-white rounded-xl p-5 border border-slate-200 shadow-xs flex flex-col justify-between">
      <div className="flex items-center justify-between">
        <span className="text-xs font-medium text-slate-500 uppercase tracking-wider">{label}</span>
        {Icon && <div className={`${KPI_TONES[tone]} p-2.5 rounded-lg`}><Icon className="w-5 h-5" /></div>}
      </div>
      <div className="mt-4">
        <h3 className="text-2xl font-bold text-slate-900">{value}</h3>
        {note && <p className="text-xs text-slate-500 mt-1 font-medium">{note}</p>}
      </div>
    </div>
  );
}

const COLS = { 3: 'lg:grid-cols-3', 4: 'lg:grid-cols-4' };
export const KpiGrid = ({ cols = 4, children }) => (
  <div className={`grid grid-cols-1 sm:grid-cols-2 ${COLS[cols]} gap-4`}>{children}</div>
);
export const Grid2 = ({ children }) => <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">{children}</div>;

export function PageHead({ title, sub, children }) {
  return (
    <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
      <div>
        <h2 className="text-xl font-bold text-slate-900">{title}</h2>
        <p className="text-sm text-slate-500 mt-1">{sub}</p>
      </div>
      {children && <div className="flex gap-3 items-center flex-wrap">{children}</div>}
    </div>
  );
}

/* ---------- Controls ---------- */
export const inputCls = 'px-3 py-2 rounded-lg border border-slate-200 text-sm bg-white text-slate-900 focus:outline-none focus:ring-2 focus:ring-blue-500';
export const Input = React.forwardRef(({ className = '', ...p }, ref) => (
  <input ref={ref} {...p} className={`${inputCls} ${className}`} />
));
export const Select = ({ className = '', children, ...p }) => (
  <select {...p} className={`${inputCls} ${className}`}>{children}</select>
);

const BTN = {
  primary: 'bg-blue-600 hover:bg-blue-700 text-white px-4 py-2 rounded-lg text-sm font-medium shadow-xs transition-colors inline-flex items-center gap-2',
  outline: 'px-4 py-2 rounded-lg text-sm font-medium border border-slate-200 text-slate-600 hover:bg-slate-50 inline-flex items-center gap-2',
  default: 'px-3 py-1.5 rounded-lg text-xs font-medium border border-slate-200 text-slate-600 hover:bg-slate-50',
  danger: 'px-3 py-1.5 rounded-lg text-xs font-medium border border-rose-200 text-rose-600 hover:bg-rose-50',
};
export const Btn = ({ variant = 'default', className = '', ...p }) => (
  <button {...p} className={`${BTN[variant]} ${className}`} />
);

export function Tabs({ list, value, onChange }) {
  return (
    <div role="tablist" className="flex gap-6 border-b border-slate-200">
      {list.map((t) => (
        <button key={t} role="tab" aria-selected={t === value} onClick={() => onChange(t)}
          className={`pb-3 -mb-px text-sm border-b-2 transition-colors ${
            t === value ? 'text-blue-600 border-blue-600 font-semibold' : 'text-slate-500 border-transparent hover:text-slate-800'}`}>
          {t}
        </button>
      ))}
    </div>
  );
}

/* ---------- Table (use inside <Card flush>) ---------- */
export function DataTable({ headers, rows, empty = 'Nothing to show.', rowClass }) {
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-left text-sm text-slate-600">
        <thead className="bg-slate-50 text-xs font-semibold text-slate-500 uppercase tracking-wider border-b border-slate-200">
          <tr>{headers.map((h) => <th key={h} className="px-4 first:pl-6 last:pr-6 py-3 whitespace-nowrap">{h}</th>)}</tr>
        </thead>
        <tbody className="divide-y divide-slate-100">
          {rows.map((r, i) => (
            <tr key={i} className={`hover:bg-slate-50/60 ${rowClass?.(i) || ''}`}>
              {r.map((c, j) => <td key={j} className={`px-4 first:pl-6 last:pr-6 py-3.5 ${j === 0 ? 'font-medium text-slate-900' : 'whitespace-nowrap'}`}>{c}</td>)}
            </tr>
          ))}
        </tbody>
      </table>
      {rows.length === 0 && <p className="px-6 py-8 text-center text-sm text-slate-500">{empty}</p>}
    </div>
  );
}

/* ---------- Charts (CSS only) ---------- */
export function BarChart({ a, b, labels, tips }) {
  return (
    <div className="h-64 flex items-end justify-between gap-2 pt-6 px-2 border-b border-slate-100">
      {a.map((v, i) => (
        <div key={i} className="flex-1 h-full flex flex-col group">
          <div className="flex-1 min-h-0 flex items-end gap-1" title={tips ? tips[i] : undefined}>
            <div style={{ height: `${v}%` }} className="flex-1 bg-blue-600/90 rounded-t-md group-hover:bg-blue-700 transition-all" />
            {b && <div style={{ height: `${b[i]}%` }} className="flex-1 bg-amber-500/90 rounded-t-md group-hover:bg-amber-600 transition-all" />}
          </div>
          <span className="text-xs font-medium text-slate-600 text-center pt-2">{labels?.[i]}</span>
        </div>
      ))}
    </div>
  );
}

export function HealthBar({ label, count, pct, color }) {
  return (
    <div>
      <div className="flex justify-between text-xs font-medium mb-1">
        <span className="text-slate-700">{label} ({pct}%)</span>
        <span className="text-slate-900">{count}</span>
      </div>
      <div className="w-full bg-slate-100 h-2 rounded-full overflow-hidden">
        <div className={`${color} h-full`} style={{ width: `${pct}%` }} />
      </div>
    </div>
  );
}

/* ---------- Toast (same look as the ERP's; sits above the chat button) ---------- */
export function Toast({ toast, onClose }) {
  if (!toast) return null;
  return (
    <div role="status" className="fixed bottom-20 right-5 z-50 flex items-center gap-3 bg-slate-900 text-white px-4 py-3 rounded-lg shadow-xl border border-slate-700">
      {toast.type === 'error'
        ? <AlertCircle className="w-5 h-5 text-rose-400 flex-shrink-0" />
        : <CheckCircle2 className="w-5 h-5 text-emerald-400 flex-shrink-0" />}
      <p className="text-sm font-medium">{toast.message}</p>
      <button onClick={onClose} aria-label="Dismiss" className="text-slate-400 hover:text-white ml-2"><X className="w-4 h-4" /></button>
    </div>
  );
}

/* ---------- Form modal (add / edit) ---------- */
// fields: [{ name, label, type: 'text'|'email'|'number'|'date'|'select', options?, required? }]
export function FormModal({ title, fields, initial = {}, submitLabel = 'Save', onSubmit, onClose }) {
  const [vals, setVals] = useState(() =>
    Object.fromEntries(fields.map((f) => [f.name, initial[f.name] ?? (f.type === 'select' ? f.options[0] : '')])));
  const first = useRef(null);
  useEffect(() => {
    first.current?.focus();
    const esc = (e) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', esc);
    return () => window.removeEventListener('keydown', esc);
  }, [onClose]);

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center">
      <div className="fixed inset-0 bg-slate-900/60 backdrop-blur-sm" onClick={onClose} />
      <div role="dialog" aria-modal="true" aria-label={title}
        className="relative bg-white rounded-xl shadow-2xl border border-slate-200 w-full max-w-lg mx-4 z-10 overflow-hidden">
        <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 bg-slate-50">
          <h3 className="font-semibold text-slate-900 text-lg">{title}</h3>
          <button onClick={onClose} aria-label="Close" className="text-slate-400 hover:text-slate-700"><X className="w-5 h-5" /></button>
        </div>
        <form onSubmit={(e) => { e.preventDefault(); onSubmit(vals); }} className="p-6 space-y-4">
          {fields.map((f, i) => (
            <div key={f.name}>
              <label className="block text-xs font-semibold text-slate-600 uppercase mb-1" htmlFor={`f-${f.name}`}>{f.label}</label>
              {f.type === 'select' ? (
                <Select id={`f-${f.name}`} className="w-full" value={vals[f.name]}
                  onChange={(e) => setVals({ ...vals, [f.name]: e.target.value })}>
                  {f.options.map((o) => <option key={o}>{o}</option>)}
                </Select>
              ) : (
                <Input id={`f-${f.name}`} ref={i === 0 ? first : undefined} className="w-full" type={f.type || 'text'}
                  required={f.required !== false} min={f.type === 'number' ? 0 : undefined} step={f.type === 'number' ? 'any' : undefined}
                  value={vals[f.name]} onChange={(e) => setVals({ ...vals, [f.name]: e.target.value })} />
              )}
            </div>
          ))}
          <div className="flex justify-end gap-3 pt-4 border-t border-slate-100">
            <Btn type="button" variant="outline" onClick={onClose}>Cancel</Btn>
            <Btn type="submit" variant="primary">{submitLabel}</Btn>
          </div>
        </form>
      </div>
    </div>
  );
}
