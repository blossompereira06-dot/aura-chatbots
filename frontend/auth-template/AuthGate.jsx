// TEMPLATE (copy to src/auth/AuthGate.jsx). Shows a login form until the user is signed in, then calls
//   children({ user, role, getToken, signOut })
// which is exactly what <AdminApp user role getToken onSignOut /> needs. Not tested against a live Supabase project yet.
import React, { useCallback, useEffect, useState } from 'react';
import { supabase } from './supabaseClient';

const Centered = ({ children }) => (
  <div className="min-h-screen bg-slate-50 flex items-center justify-center p-6 text-slate-600 text-sm">{children}</div>
);

function LoginForm() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e) {
    e.preventDefault();
    setBusy(true); setError('');
    const { error: err } = await supabase.auth.signInWithPassword({ email, password });
    if (err) setError(err.message);              // e.g. "Invalid login credentials"
    setBusy(false);
  }

  return (
    <Centered>
      <form onSubmit={submit} className="bg-white rounded-xl border border-slate-200 shadow-xs p-8 w-full max-w-sm space-y-4">
        <div>
          <h1 className="text-xl font-bold text-slate-900">AURA Owner Console</h1>
          <p className="text-sm text-slate-500 mt-1">Sign in with your store account.</p>
        </div>
        <div>
          <label htmlFor="email" className="block text-xs font-semibold text-slate-600 uppercase mb-1">Email</label>
          <input id="email" type="email" required autoFocus value={email} onChange={(e) => setEmail(e.target.value)}
            className="w-full px-3 py-2 rounded-lg border border-slate-200 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" />
        </div>
        <div>
          <label htmlFor="password" className="block text-xs font-semibold text-slate-600 uppercase mb-1">Password</label>
          <input id="password" type="password" required value={password} onChange={(e) => setPassword(e.target.value)}
            className="w-full px-3 py-2 rounded-lg border border-slate-200 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500" />
        </div>
        {error && <p role="alert" className="text-sm text-rose-600 bg-rose-50 border border-rose-200 rounded-lg px-3 py-2">{error}</p>}
        <button type="submit" disabled={busy}
          className="w-full bg-blue-600 hover:bg-blue-700 disabled:opacity-60 text-white px-4 py-2 rounded-lg text-sm font-medium">
          {busy ? 'Signing in...' : 'Sign in'}
        </button>
      </form>
    </Centered>
  );
}

export default function AuthGate({ children }) {
  const [session, setSession] = useState(undefined);   // undefined = still loading, null = signed out
  const [profile, setProfile] = useState(undefined);   // { role, name } once loaded

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data: sub } = supabase.auth.onAuthStateChange((_event, s) => setSession(s));
    return () => sub.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (!session) { setProfile(undefined); return undefined; }
    let cancelled = false;
    (async () => {
      // The role comes from the DATABASE (user_profiles.role via current_user_role()), never from anything the user can edit.
      const [{ data: role }, { data: row }] = await Promise.all([
        supabase.rpc('current_user_role'),
        supabase.from('user_profiles').select('full_name').eq('id', session.user.id).maybeSingle(),
      ]);
      if (!cancelled) setProfile({ role: role || null, name: row?.full_name || session.user.email });
    })();
    return () => { cancelled = true; };
  }, [session]);

  const getToken = useCallback(async () => (await supabase.auth.getSession()).data.session?.access_token ?? null, []);
  const signOut = useCallback(() => supabase.auth.signOut(), []);

  if (session === undefined || (session && profile === undefined)) return <Centered>Loading...</Centered>;
  if (!session) return <LoginForm />;
  return children({ user: { name: profile.name, email: session.user.email, role: profile.role }, role: profile.role, getToken, signOut });
}
