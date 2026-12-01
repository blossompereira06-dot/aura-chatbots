# AURA Chatbot ↔ Module Integration Context

> **For AI coding assistants.** A teammate pasted this file so you can write code that links THEIR module to the AURA chatbots.
> Read sections 1-7 for context, then follow section 8 using the details in section 9 (filled in by the teammate).
> If section 9 is incomplete, ask the teammate for the missing fields before writing code. Do not guess routes or table names.

---------------------------------------------------------------------------------------------------

## 1. What this is
Three chatbots were built for the AURA retail project:

| Bot | Audience | Does what |
|---|---|---|
| **Owner Finance Assistant** | store owner / admin (owner console) | answers finance questions: profit, expenses, supplier spend, unpaid invoices, open purchase orders |
| **Stock & Supplier Assistant** (manager) | store manager (admin may use it too) | stock levels, low stock, pending restock requests, supplier list and performance |
| **Customer Assistant** | shoppers in the B2C app | product search, "where is my order?", store info |

Role scoping (enforced on the SERVER from the verified login, never from the browser): the **finance** bot and its tools are `admin` only;
the **manager** bot is `manager` + `admin`; managers can never reach finance tools. In the owner console the admin sees ONE chat with a
switch (Finance | Stock & suppliers); the manager dashboard embeds `ManagerChat`.

**New feature: action buttons.** After a chatbot answer, 0-3 buttons can appear (e.g. "Review purchase orders").
Clicking one **opens the screen that owns that action** (a teammate's module). The chatbot never performs the action itself.
Your job (as a teammate's AI) is to connect your module's screen to a button.

## 2. Project background and NON-NEGOTIABLE rules
- AURA (AI layer) and the ERP (operational system) are **two separate apps**. The ERP is the source of truth. AURA calls the ERP through its API only.
- ERP = React + Tailwind + **Supabase (PostgreSQL)**; repo `RheaRods/aura-erp`. AURA AI service = **Python FastAPI**.
- **AI never writes to the ERP.** The chatbots are read-only. A human always validates important actions.
- Every human-approval (HITL) screen must have: **AI output shown, Edit option, Confirm button, Reject button, and an audit-log entry on any action.**
- The chatbot only answers from data fetched from the ERP (never from the model's memory) and says "not connected yet" when data is missing.
- Action buttons are **navigation only**. The destination screen does the real work and must enforce login + role + database RLS itself.
- Secrets (Gemini key, Supabase keys) live only in backend `.env`. Never commit `.env`. Use the Supabase **anon** key only; never the service_role key.

## 3. Architecture
```
 Browser (React widget)                    AURA backend (FastAPI)                       ERP (Supabase Postgres)
 ┌──────────────────────┐  POST /chat/...  ┌────────────────────────────┐   REST + user JWT   ┌──────────────┐
 │ ChatWidget           │ ───────────────► │ Gemini picks a READ-ONLY   │ ──────────────────► │ tables/views │
 │  - shows reply       │                  │ tool; Python fetches data  │ ◄────────────────── │ (RLS applies)│
 │  - shows buttons     │ ◄─────────────── │ & does the maths; Gemini   │                     └──────────────┘
 │  - opens screens     │  reply + actions │ phrases the answer;        │
 └──────────────────────┘                  │ RULES (not Gemini) choose  │
        │ click button                     │ the action buttons         │
        ▼                                  └────────────────────────────┘
 teammate's screen (does the real work with HITL controls)
```

## 4. Guarantees the chatbot already provides (keep them true)
1. Gemini can call only the tools in `backend/app/tools.py` (all read-only). Python computes numbers.
2. Action buttons come from deterministic rules in `backend/app/actions.py`, **not from Gemini**. The AI cannot invent a destination.
3. Only ids in `REGISTRY` can reach the browser, and only for the right audience (`admin`, `manager` or `customer`).
4. Params are whitelisted per action and sanitised (letters, digits, space, `. - & _ '`, max 40 chars). Send **identifiers**, never secrets or personal data.
5. Every chat turn and every button click is appended to `chat_audit.jsonl`.

## 5. HTTP API contract (platform-neutral: web or mobile)
Base URL: `http://localhost:8000` in development (`VITE_AURA_API_URL` on the web frontend).
Auth: header `Authorization: Bearer <Supabase access token>`. Owner bot requires role `admin`; customer bot works logged-out (catalogue/store info only) but orders need login.

**POST `/chat/admin`** (admin) · **POST `/chat/manager`** (manager, admin) · **POST `/chat/customer`**
```json
// request
{ "message": "Who owes me money?", "history": [ {"role":"user","content":"..."}, {"role":"assistant","content":"..."} ] }

// response 200
{
  "reply": "You have ₹42,700 outstanding across 2 invoices; 1 is overdue ...",
  "tools_used": ["get_receivables"],
  "demo_data": true,
  "request_id": "b2b39546",
  "actions": [ { "id": "review_overdue_invoices", "label": "View overdue invoices", "params": {} } ]
}
```
Errors: 401 login required · 403 not admin · 422 bad input · 429 rate limit · 502 ERP/LLM down · 503 not configured.

**POST `/chat/action-click`** (audit only; does NOT perform anything)
```json
{ "kind": "admin" | "manager" | "customer", "request_id": "b2b39546", "action_id": "review_overdue_invoices" }   // -> {"ok": true}
```

## 6. The action contract
An **action** = `{ id, label, params }`.
- `id` is a stable snake_case string registered in `backend/app/actions.py` (`REGISTRY`).
- `label` is the button text (defined in the registry, not by the AI).
- `params` is a small string→string map (e.g. `{"po_number":"PO-2041"}`). Only keys listed in the registry entry survive.
- Max 3 buttons per answer; duplicates removed; none appear when data is missing/errored.

Frontend resolves `id` → destination in `src/chatbot/actionRoutes.js` (`ACTION_ROUTES`). Destination types:
```js
{ type: 'tab', tab: 'procurement', params: { po: 'PO-2041' } }   // a tab inside the owner console (hash: #procurement?po=PO-2041)
{ type: 'url', href: '/aura-erp/?route=suppliers&product=Kunafa' } // another screen/app; same-site path or an allow-listed origin only
```
Mobile apps: ignore `actions[].label` styling, map `id` → a native screen yourself, using `params`.

## 7. Files and who edits what
| File | Purpose | Teammate edits? |
|---|---|---|
| `backend/app/actions.py` | registry of action ids + the rules that decide when a button appears | **Yes** (add your action + rule) |
| `backend/app/tools.py` | read-only tools Gemini may call (+ system prompts) | Only if your rule needs data the bot doesn't fetch yet |
| `backend/app/erp.py` | all data access (`SupabaseSource` real, `MockSource` demo); table names in `SCHEMA` | Only to add a data method for a new tool |
| `backend/app/main.py`, `llm.py` | API + Gemini loop | No |
| `backend/tests/test_chatbots.py` | tests (35 passing) | **Yes** (add a test for your rule) |
| `src/chatbot/actionRoutes.js` | maps action id → destination screen | **Yes** (the only frontend file you must edit) |
| `src/chatbot/ChatWidget.jsx` | renders chat + buttons | No |
| `src/admin/layout.jsx` + `AdminApp.jsx` | owner-console tabs / routing | Only if your screen is a new console tab |

Tools currently available to the **admin** bot and the result keys rules can use:
- `get_finance_summary` → `{period, revenue, expenses, procurement_spend, estimated_net_profit, demo_data}`
- `get_procurement_spend` → `{period, total, po_count, by_vendor[], basis}`
- `get_expense_breakdown` → `{period, total, by_category[]}`
- `get_receivables` → `{total_outstanding, count, overdue_count, invoices[]}`
- `get_open_purchase_orders` → `{purchase_orders: [{po_number, vendor, status, total, expected_delivery}]}`

**Manager** bot (`MANAGER_TOOLS`, all read-only; no finance tools):
- `get_stock_level` → `{count, items[{sku, product, quantity, location}]}`
- `get_low_stock` → `{basis, count, items[{sku, product, quantity, reorder_level}]}` (uses each item's `reorder_level` when the ERP has it; otherwise a simple threshold, stated in `basis`)
- `get_suppliers` → `{query, count, suppliers[{name, status, rating, payment_terms, phone, email, is_verified, source_type}]}` (search by supplier NAME only)
- `get_supplier_performance` → `{vendor, status, rating_out_of_5, evaluations_count, avg_quality, avg_delivery, avg_cost, avg_overall, latest_ai_score}` or `{found:false}`
- `get_pending_restock_requests` → `{requests[{request_number, title, vendor, estimate, required_date}]}`
- `get_open_purchase_orders` (same as the finance bot)
Not in the bot: demand forecasts and supplier discovery (other modules). The bot hands off to them with buttons (`search_suppliers`, `review_low_stock`, ...).

**Customer** bot: `search_products` → `{count, products[{name,category,retail_price,stock_status}]}` · `get_my_orders` → `{orders[]}` · `get_order_status` → `{order{order_number,status,total_amount,created_at,delivery_status}}` · `get_store_info`.
A missing-data result looks like `{"available": false, "reason": "..."}` and never produces a button.

## 8. How to link a module (checklist + templates)

### Step A: Register the action and its trigger (backend)
In `backend/app/actions.py`:
```python
# 1) add to the REGISTRY list
ActionDef("review_supplier_options", "Compare suppliers", "manager", ("product",),   # audience: admin | manager | customer
          owner="Supplier Discovery module", when="a trending product was shown"),

# 2) add a rule inside suggest_actions(), in the matching `if kind == ...:` chain (admin / manager / customer)
elif tool == "get_trending_products" and res.get("products"):
    out.append(_make("review_supplier_options", {"product": res["products"][0].get("name")}))
```
- Keep rules **deterministic** (based on tool results), never on the AI's text.
- Use `params` only for identifiers the destination needs to open the right item.
- If your trigger needs data the bot doesn't fetch yet, add a **read-only** tool:
  `Tool(name, description, json_schema, fn)` in `tools.py` appended to `ADMIN_TOOLS` (or `CUSTOMER_TOOLS`), with a data method added to **both** `SupabaseSource` and `MockSource` in `erp.py`. Read-only. Wrap missing tables in `Unavailable` (the `_safe` decorator already converts it to `{"available": false}`).

### Step B: Map the action to your screen (frontend)
In `src/chatbot/actionRoutes.js`, add an entry to `ACTION_ROUTES`:
```js
// screen is a TAB inside the owner console:
review_supplier_options: (p) => ({ type: 'tab', tab: 'suppliers', params: { product: p.product } }),

// screen lives in the ERP app (aura-erp App.jsx):
review_supplier_options: (p) => ({ type: 'url', href: erpUrl({ route: 'suppliers', product: p.product }) }),

// screen lives in another app / the B2C app (same site):
track_order: (p) => ({ type: 'url', href: `/orders/${encodeURIComponent(p.order_number)}` }),
```
For a **new console tab**: add `{ id: 'suppliers', label: 'Suppliers', title: 'Supplier Options', icon: SomeLucideIcon }` to a group in `src/admin/layout.jsx`, add the page to the `pages` map in `AdminApp.jsx`, and pass `params` as a prop, e.g. `<SuppliersPage focus={params.product} />`.
(`AdminApp` already parses hashes like `#suppliers?product=Kunafa` into `params` and remounts the page when they change.)

### Step C: Make the destination screen open the right item
The screen must **read the param, pre-select that item, and still enforce its own checks.**
- Console tab: receive `params` as props (see above) and highlight/open the item (example: `ProcurementPage` highlights the row whose id equals `params.po`; `FinancePage` opens the tab named in `params.tab`).
- ERP `App.jsx` (state-based routing, no URL router): add once, near the top of `App()`:
```jsx
const q = new URLSearchParams(window.location.search);
const [currentRoute, setCurrentRoute] = useState(VALID_ROUTES.includes(q.get('route')) ? q.get('route') : 'dashboard');
// pass q.get('product') etc. to the screen as props
```
- If the screen performs an approval/validation it must be a proper HITL screen: AI output shown · Edit · Confirm · Reject · audit-log entry. The chatbot link is only a shortcut to it.
- The screen must require login and the correct role itself. A hidden or visible button is **not** security.

### Step D: Test
1. Backend rule test, add to `backend/tests/test_chatbots.py` (helper `R(tool, result, args)` exists):
```python
def test_supplier_action():
    out = suggest_actions("admin", [R("get_trending_products", {"products": [{"name": "Kunafa Chocolate"}]})])
    assert out[0]["id"] == "review_supplier_options" and out[0]["params"] == {"product": "Kunafa Chocolate"}
```
   Run from `backend/` with the venv active: `python -m pytest -q` (all tests must pass).
2. Manual check: start backend (`uvicorn app.main:app --reload --port 8000`, with `AURA_DEMO_MODE=true`) and the frontend (`npm run dev`), open `http://localhost:5173/`, ask the question that should trigger your button, click it, confirm the right screen/item opens, then check `backend/chat_audit.jsonl` has an `action_clicked` line.

### Step E: Done-checklist
- [ ] Action id is unique snake_case, registered with correct audience
- [ ] Rule is deterministic and returns nothing when data is missing
- [ ] Params are identifiers only (≤40 chars, safe characters)
- [ ] `ACTION_ROUTES` entry added; screen opens the right item
- [ ] Destination screen enforces login/role and has HITL controls where it changes data
- [ ] Test added; `python -m pytest -q` passes; `npm run build` passes
- [ ] No secrets committed; no write access added to the chatbot

## 9. TEAMMATE FILL-IN (complete this before asking the AI to write code)
```
Module name:
Owner (teammate name):
Audience:                      admin (owner console)  |  manager (manager dashboard)  |  customer (B2C app)
Screen name:
Where the screen lives:        owner-console tab  |  ERP app (aura-erp)  |  B2C web  |  B2C mobile (framework: ____ )
Route / URL pattern:           e.g. /aura-erp/?route=suppliers&product=<name>   or   #suppliers?product=<name>
Which item should open:        param name(s), e.g. product, po_number
What should make the button appear (chatbot question + data): e.g. "when the owner asks about trending products and the result lists any"
Does the screen check login + role itself?   yes | no (if no, fix first)
HITL controls on the screen:   AI output / Edit / Confirm / Reject / audit log  (tick what exists)
Data the bot needs that it doesn't have yet (table/view names, columns): 
```

## 10. Current action registry
| id | audience | label | params | appears when | destination today |
|---|---|---|---|---|---|
| `review_purchase_orders` | admin | Review purchase orders | `po_number` | open POs returned (id only if exactly 1) | console tab **Procurement** (row highlighted). **Replace with the PO-approval screen.** |
| `review_overdue_invoices` | admin | View overdue invoices | - | `overdue_count > 0` | console tab **Finance → Invoices** |
| `open_finance` | admin | Open Finance | - | finance summary / expense breakdown shown | console tab **Finance** |
| `open_procurement` | admin | Open Procurement | - | procurement spend shown | console tab **Procurement** |
| `review_low_stock` | manager | Review low stock | - | `get_low_stock` found items | console tab **Products & Inventory** (demo). **Inventory-screen owner sets the real route.** |
| `start_restock_request` | manager | Start a restock request | `product` (only if exactly 1 low item) | low-stock items found | **PLACEHOLDER** ERP `?route=procurement&product=<name>`: restock/request-form owner sets the real route |
| `review_restock_requests` | manager | Review restock requests | `request_number` (only if exactly 1) | pending restock requests, or open POs, found | **PLACEHOLDER** ERP `?route=procurement&request=<no>`: request-approval (HITL) owner sets it |
| `search_suppliers` | manager | Search for new suppliers | `product` | exactly 1 low-stock item, or a supplier-name search found nothing | **PLACEHOLDER** ERP `?route=suppliers&product=<name>`: **Supplier Discovery owner** sets it |
| `track_order` | customer | Track my order | `order_number` | customer's own order found | **PLACEHOLDER** `/orders/<n>`: B2C owner sets real path |
| `view_products` | customer | See in the shop | `query` | product search had results | **PLACEHOLDER** `/products?search=<q>`: B2C owner sets real path |

## 11. Don'ts
- Don't give the manager bot any finance tool, and don't choose tools by anything the browser sends: the role comes from the verified login.
- Don't let the chatbot write to the ERP, send emails, place/cancel orders, approve, or pay. Navigation only.
- Don't let Gemini choose or craft URLs or action ids. Rules in `actions.py` only.
- Don't put names, emails, tokens, prices or other sensitive data in `params`; send ids.
- Don't open external websites from a button (only same-site paths or origins listed in `VITE_ACTION_ALLOWED_ORIGINS`).
- Don't rely on the button being hidden for security: enforce roles on the destination and in database RLS.
- Don't rename or remove existing action ids (the audit log and other modules reference them).
- Don't commit `.env`, API keys or the Supabase service_role key.

## 12. Prompt for your AI (copy this under the pasted file)
> You are helping me connect my module to the AURA chatbot. Read the context above. My details are in section 9 (below).
> Follow section 8 exactly: (A) add the action + rule in `backend/app/actions.py` (add a read-only tool only if needed), (B) add the route in `src/chatbot/actionRoutes.js`, (C) make my screen open the right item and keep login/role checks and HITL controls, (D) add a pytest and tell me how to test manually.
> Give me complete code for every changed file, say which file each snippet goes in, and don't touch anything else. Keep the chatbot read-only and navigation-only.
> **My section 9 details:** (paste here)
