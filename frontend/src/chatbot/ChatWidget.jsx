import React, { useEffect, useRef, useState } from 'react';
import { MessageCircle, Send, X, Trash2, ArrowRight } from 'lucide-react';
import { sendChat, logActionClick } from './chatApi';

// Static class maps (Tailwind needs full class names at build time)
const THEMES = {
  admin: { btn: 'bg-blue-600 hover:bg-blue-700', head: 'bg-slate-900', user: 'bg-blue-600 text-white', chip: 'border-blue-600 text-blue-700 hover:bg-blue-50' },
  manager: { btn: 'bg-blue-600 hover:bg-blue-700', head: 'bg-slate-900', user: 'bg-blue-600 text-white', chip: 'border-blue-600 text-blue-700 hover:bg-blue-50' },
  customer: { btn: 'bg-blue-600 hover:bg-blue-700', head: 'bg-blue-700', user: 'bg-blue-600 text-white', chip: 'border-blue-600 text-blue-700 hover:bg-blue-50' },
};

// tiny safe formatter: **bold** and "- " bullets, no HTML injection
function Rich({ text }) {
  return text.split('\n').map((line, i) => {
    const bullet = /^\s*[-•*]\s+/.test(line);
    const body = line.replace(/^\s*[-•*]\s+/, '');
    const parts = body.split(/\*\*(.+?)\*\*/g).map((p, j) => (j % 2 ? <b key={j}>{p}</b> : p));
    return <div key={i} className={bullet ? 'pl-3 -indent-3' : ''}>{bullet ? '• ' : ''}{parts}</div>;
  });
}

// modes (optional): [{ id, kind, label, greeting, suggestions }]  -> shows a switch in the header (e.g. Finance | Stock & suppliers)
export default function ChatWidget({ kind: kindProp = 'admin', title, subtitle, suggestions: sugProp = [], getToken, greeting: greetProp, onAction, modes, onSessionExpired }) {
  const [modeId, setModeId] = useState(modes?.[0]?.id);
  const mode = modes?.find((m) => m.id === modeId);
  const kind = mode?.kind || kindProp;
  const greeting = mode?.greeting || greetProp;
  const suggestions = mode?.suggestions || sugProp;
  const t = THEMES[kind];
  const [open, setOpen] = useState(false);
  const [msgs, setMsgs] = useState([]);
  const [input, setInput] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const endRef = useRef(null);

  useEffect(() => { endRef.current?.scrollIntoView({ behavior: 'smooth' }); }, [msgs, busy, open]);

  async function send(text) {
    const message = (text ?? input).trim();
    if (!message || busy) return;
    setInput(''); setError('');
    const next = [...msgs, { role: 'user', content: message }];
    setMsgs(next); setBusy(true);
    try {
      const token = getToken ? await getToken() : null;
      const out = await sendChat(kind, message, msgs, token);
      setMsgs([...next, { role: 'assistant', content: out.reply, demo: out.demo_data, actions: out.actions || [], requestId: out.request_id }]);
    } catch (e) {
      setError(e.message);
      if (e.status === 401) onSessionExpired?.();      // let the host app send the user back to the login screen
    } finally {
      setBusy(false);
    }
  }

  function switchMode(id) {
    if (id === modeId) return;
    setModeId(id); setMsgs([]); setError(''); setInput('');      // a different bot starts a fresh conversation
  }

  async function handleAction(m, a) {
    setError('');
    const token = getToken ? await getToken() : null;
    logActionClick(kind, m.requestId, a.id, token);           // audit only; the chatbot never performs the action
    const opened = onAction ? onAction(a) : false;
    if (opened === false) setError("That page isn't connected yet.");
  }

  if (!open) {
    return (
      <button onClick={() => setOpen(true)} aria-label={`Open ${title}`}
        className={`fixed bottom-5 right-5 z-50 flex items-center gap-2 rounded-full px-4 py-3 text-white shadow-lg ${t.btn}`}>
        <MessageCircle className="w-5 h-5" /> <span className="text-sm font-medium">{title}</span>
      </button>
    );
  }

  return (
    <div role="dialog" aria-label={title}
      className="fixed bottom-5 right-5 z-50 flex flex-col w-[min(380px,calc(100vw-2rem))] h-[min(560px,calc(100vh-2.5rem))] bg-white rounded-2xl shadow-2xl border border-slate-200 overflow-hidden">
      <div className={`flex items-center justify-between px-4 py-3 text-white ${t.head}`}>
        <div><b className="block text-sm">{title}</b><small className="opacity-80 text-xs">{subtitle}</small></div>
        <div className="flex gap-1">
          <button onClick={() => { setMsgs([]); setError(''); }} aria-label="Clear chat" className="p-1.5 rounded hover:bg-white/15"><Trash2 className="w-4 h-4" /></button>
          <button onClick={() => setOpen(false)} aria-label="Close chat" className="p-1.5 rounded hover:bg-white/15"><X className="w-4 h-4" /></button>
        </div>
      </div>

      {modes && modes.length > 1 && (
        <div role="tablist" aria-label="Assistant" className="flex gap-1 p-1.5 bg-slate-100 border-b border-slate-200">
          {modes.map((m) => (
            <button key={m.id} role="tab" aria-selected={m.id === modeId} onClick={() => switchMode(m.id)}
              className={`flex-1 text-xs font-medium rounded-md py-1.5 transition-colors ${
                m.id === modeId ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500 hover:text-slate-800'}`}>
              {m.label}
            </button>
          ))}
        </div>
      )}

      <div className="flex-1 overflow-y-auto p-3 space-y-2.5 bg-slate-50 text-sm" aria-live="polite">
        {msgs.length === 0 && (
          <>
            <div className="bg-white border border-slate-200 rounded-xl p-3 text-slate-700">{greeting}</div>
            <div className="flex flex-wrap gap-2">
              {suggestions.map((s) => (
                <button key={s} onClick={() => send(s)} className={`text-xs border rounded-full px-3 py-1.5 bg-white ${t.chip}`}>{s}</button>
              ))}
            </div>
          </>
        )}
        {msgs.map((m, i) => (
          <div key={i} className={m.role === 'user' ? 'flex justify-end' : 'flex justify-start'}>
            <div className={`max-w-[85%] rounded-xl px-3 py-2 ${m.role === 'user' ? t.user : 'bg-white border border-slate-200 text-slate-800'}`}>
              {m.role === 'user' ? m.content : <Rich text={m.content} />}
              {m.demo && <div className="mt-1 text-[11px] text-amber-700">Demo data</div>}
              {m.actions?.length > 0 && (
                <div className="mt-2 pt-2 border-t border-slate-100 flex flex-wrap gap-2">
                  {m.actions.map((a) => (
                    <button key={a.id} onClick={() => handleAction(m, a)}
                      className={`inline-flex items-center gap-1 text-xs font-medium border rounded-lg px-2.5 py-1.5 bg-white ${t.chip}`}>
                      {a.label} <ArrowRight className="w-3 h-3" />
                    </button>
                  ))}
                </div>
              )}
            </div>
          </div>
        ))}
        {busy && <div className="text-slate-400 text-xs px-1">Thinking…</div>}
        {error && <div role="alert" className="text-xs bg-red-50 text-red-700 border border-red-200 rounded-lg px-3 py-2">{error}</div>}
        <div ref={endRef} />
      </div>

      <form onSubmit={(e) => { e.preventDefault(); send(); }} className="flex gap-2 p-3 border-t border-slate-200 bg-white">
        <input value={input} onChange={(e) => setInput(e.target.value)} maxLength={1000} placeholder="Type your question…"
          aria-label="Message" className="flex-1 border border-slate-300 rounded-lg px-3 py-2 text-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-slate-500" />
        <button type="submit" disabled={busy || !input.trim()} aria-label="Send"
          className={`rounded-lg px-3 text-white disabled:opacity-40 ${t.btn}`}><Send className="w-4 h-4" /></button>
      </form>
    </div>
  );
}
