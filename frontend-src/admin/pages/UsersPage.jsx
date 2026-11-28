import React, { useState } from 'react';
import { Shield, UserPlus } from 'lucide-react';
import { Card, PageHead, DataTable, Tag, Btn, Input, Select, FormModal } from '../ui';

const FIELDS = [
  { name: 'name', label: 'Full name' },
  { name: 'email', label: 'Email', type: 'email' },
  { name: 'role', label: 'Role / permission level', type: 'select', options: ['Manager', 'Staff', 'Admin'] },
];

export default function UsersPage({ users, onToggleStatus, onSaveUser }) {
  const [q, setQ] = useState('');
  const [role, setRole] = useState('All roles');
  const [status, setStatus] = useState('All statuses');
  const [modal, setModal] = useState(null); // null | { user? }

  const filtered = users.filter((u) =>
    (u.name + u.email).toLowerCase().includes(q.toLowerCase()) &&
    (role === 'All roles' || u.role === role) && (status === 'All statuses' || u.status === status));

  return (
    <div className="space-y-6">
      <PageHead title="User Management" sub="Add, edit and activate or deactivate Admin, Manager and Staff accounts.">
        <Btn variant="primary" onClick={() => setModal({})}><UserPlus className="w-4 h-4" /> Add User</Btn>
      </PageHead>

      <div className="flex gap-3 items-center flex-wrap">
        <Input placeholder="Search name or email" aria-label="Search users" value={q} onChange={(e) => setQ(e.target.value)} />
        <Select aria-label="Filter by role" value={role} onChange={(e) => setRole(e.target.value)}>
          <option>All roles</option><option>Admin</option><option>Manager</option><option>Staff</option>
        </Select>
        <Select aria-label="Filter by status" value={status} onChange={(e) => setStatus(e.target.value)}>
          <option>All statuses</option><option>Active</option><option>Inactive</option>
        </Select>
      </div>

      <Card flush>
        <DataTable
          headers={['User', 'Email', 'Role', 'Last login', 'Status', 'Actions']}
          empty="No users match your filters."
          rows={filtered.map((u) => [
            <span key="n" className="flex items-center gap-3 font-semibold text-slate-900">
              <span className="w-8 h-8 rounded-full bg-slate-100 text-slate-700 flex items-center justify-center font-bold text-xs">
                {u.name.split(' ').map((p) => p[0]).join('').slice(0, 2).toUpperCase()}
              </span>{u.name}
            </span>,
            u.email,
            <span key="r" className="inline-flex items-center gap-1.5 text-xs font-medium text-slate-700 bg-slate-100 px-2.5 py-1 rounded-md">
              <Shield className="w-3 h-3 text-blue-600" /> {u.role}
            </span>,
            <span key="l" className="text-slate-500">{u.lastLogin}</span>,
            <Tag key="s">{u.status}</Tag>,
            <span key="a" className="flex gap-2">
              <Btn onClick={() => setModal({ user: u })}>Edit</Btn>
              {u.role !== 'Admin' && (u.status === 'Active'
                ? <Btn variant="danger" onClick={() => onToggleStatus(u.email)}>Deactivate</Btn>
                : <Btn onClick={() => onToggleStatus(u.email)}>Activate</Btn>)}
            </span>,
          ])}
        />
      </Card>

      {modal && (
        <FormModal title={modal.user ? 'Edit User' : 'Add New User'} fields={FIELDS} initial={modal.user}
          submitLabel={modal.user ? 'Save changes' : 'Add user'}
          onClose={() => setModal(null)}
          onSubmit={(v) => { onSaveUser(v, modal.user?.email); setModal(null); }} />
      )}
    </div>
  );
}
