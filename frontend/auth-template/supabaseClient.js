// TEMPLATE (copy to src/auth/supabaseClient.js). Needs:  npm install @supabase/supabase-js
// and in frontend/.env:  VITE_SUPABASE_URL=https://YOUR-PROJECT.supabase.co   VITE_SUPABASE_ANON_KEY=<anon public key>
// The anon key is public by design. NEVER use the service_role key in the frontend.
import { createClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL;
const anon = import.meta.env.VITE_SUPABASE_ANON_KEY;
if (!url || !anon) throw new Error('Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY (frontend .env, and Vercel project settings), then restart/redeploy.');

export const supabase = createClient(url, anon);   // keeps the session and refreshes the token automatically
