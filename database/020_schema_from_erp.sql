-- =============================================================================
-- AURA sandbox schema (structure only, NO data)
-- Generated from the ERP team's docs/schema/live_schema.md (live DB dump, 2026-12-02).
-- Run ONCE, in an EMPTY Supabase project of your own (never the shared one).
-- Creates: enums, sequences, 39 tables (PKs, UNIQUEs, CHECKs), then foreign keys.
-- Not created: functions/triggers, indexes, row-level security, policies
-- (Aura only reads tables; your direct DB connection does not need them).
-- user_profiles references Supabase's built-in auth.users, which every project has.
-- =============================================================================

CREATE TYPE created_by AS ENUM ('ai', 'human');
CREATE TYPE delivery_ref_type AS ENUM ('purchase_order', 'sales_order');
CREATE TYPE delivery_status AS ENUM ('ordered', 'confirmed', 'dispatched', 'out_for_delivery', 'delivered');
CREATE TYPE ocr_status AS ENUM ('pending', 'extracted', 'validated', 'pushed_to_erp');
CREATE TYPE payment_method AS ENUM ('cod', 'upi', 'card', 'pos_instore');
CREATE TYPE payment_status AS ENUM ('pending', 'paid', 'failed', 'refunded');
CREATE TYPE po_trigger_source AS ENUM ('low_stock_prediction', 'trend_detected', 'manual');
CREATE TYPE product_match_score AS ENUM ('high', 'medium', 'low');
CREATE TYPE purchase_order_status AS ENUM ('draft', 'pending_approval', 'approved', 'sent', 'confirmed', 'dispatched', 'delivered', 'rejected');
CREATE TYPE supplier_source AS ENUM ('existing', 'discovered');
CREATE TYPE user_role AS ENUM ('admin', 'manager', 'staff');

CREATE SEQUENCE activity_log_log_id_seq;
CREATE SEQUENCE ai_chat_logs_log_id_seq;
CREATE SEQUENCE ai_recommendations_recommend_id_seq;
CREATE SEQUENCE customers_customer_id_seq;
CREATE SEQUENCE delivery_partners_partner_id_seq;
CREATE SEQUENCE delivery_tracking_tracking_id_seq;
CREATE SEQUENCE demand_forecast_forecast_id_seq;
CREATE SEQUENCE forecast_features_feature_id_seq;
CREATE SEQUENCE inventory_batches_batch_id_seq;
CREATE SEQUENCE inventory_opportunities_opportunity_id_seq;
CREATE SEQUENCE invoice_line_items_line_id_seq;
CREATE SEQUENCE invoices_invoice_id_seq;
CREATE SEQUENCE item_master_product_id_seq;
CREATE SEQUENCE payments_payment_id_seq;
CREATE SEQUENCE purchase_order_items_po_item_id_seq;
CREATE SEQUENCE sales_order_sale_id_seq;
CREATE SEQUENCE stock_ledger_ledger_id_seq;
CREATE SEQUENCE supplier_order_history_history_id_seq;
CREATE SEQUENCE supplier_products_id_seq;
CREATE SEQUENCE suppliers_supplier_id_seq;
CREATE SEQUENCE trend_insights_insights_id_seq;
CREATE SEQUENCE trend_search_runs_run_id_seq;
CREATE SEQUENCE trend_source_source_id_seq;
CREATE SEQUENCE users_user_id_seq;

CREATE TABLE activity_log (
  log_id integer NOT NULL DEFAULT nextval('activity_log_log_id_seq'::regclass),
  event_type character varying NOT NULL,
  reference_table character varying,
  reference_id integer,
  description text,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT activity_log_pkey PRIMARY KEY (log_id)
);

CREATE TABLE ai_chat_logs (
  log_id integer NOT NULL DEFAULT nextval('ai_chat_logs_log_id_seq'::regclass),
  user_id integer NOT NULL,
  query_text text NOT NULL,
  response_text text,
  related_module character varying,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT ai_chat_logs_pkey PRIMARY KEY (log_id)
);

CREATE TABLE ai_recommendations (
  recommend_id integer NOT NULL DEFAULT nextval('ai_recommendations_recommend_id_seq'::regclass),
  product_id integer,
  product_name character varying,
  recommendation_type character varying,
  reason text,
  recommend_qty integer,
  priority character varying,
  status character varying DEFAULT 'pending'::character varying,
  original_payload_json jsonb,
  edited boolean DEFAULT false,
  payload_json jsonb,
  rejection_reason text,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT ai_recommendations_pkey PRIMARY KEY (recommend_id)
);

CREATE TABLE approval_thresholds (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  role text NOT NULL,
  max_amount numeric NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT approval_thresholds_role_check CHECK (role = ANY (ARRAY['buyer'::text, 'manager'::text, 'admin'::text])),
  CONSTRAINT approval_thresholds_pkey PRIMARY KEY (id)
);

CREATE TABLE audit_log (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid,
  action text NOT NULL,
  entity_type text,
  entity_id uuid,
  old_values jsonb,
  new_values jsonb,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT audit_log_entity_type_check CHECK (entity_type = ANY (ARRAY['procurement_request'::text, 'purchase_order'::text, 'vendor'::text, 'goods_receipt'::text, 'vendor_evaluation'::text, 'procurement_shortlist'::text, 'po_dispatch_attempt'::text, 'vendor_response'::text])),
  CONSTRAINT audit_log_pkey PRIMARY KEY (id)
);

CREATE TABLE customers (
  customer_id integer NOT NULL DEFAULT nextval('customers_customer_id_seq'::regclass),
  phone character varying NOT NULL,
  otp_verified boolean DEFAULT false,
  name character varying,
  address text,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT customers_pkey PRIMARY KEY (customer_id),
  CONSTRAINT customers_phone_unique UNIQUE (phone)
);

CREATE TABLE delivery_partners (
  partner_id integer NOT NULL DEFAULT nextval('delivery_partners_partner_id_seq'::regclass),
  name character varying NOT NULL,
  phone character varying,
  vehicle_type character varying,
  is_available boolean DEFAULT true,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT delivery_partners_pkey PRIMARY KEY (partner_id)
);

CREATE TABLE delivery_tracking (
  tracking_id integer NOT NULL DEFAULT nextval('delivery_tracking_tracking_id_seq'::regclass),
  reference_type delivery_ref_type NOT NULL,
  reference_id integer NOT NULL,
  driver_id integer,
  status delivery_status DEFAULT 'ordered'::delivery_status,
  updated_at timestamp without time zone DEFAULT now(),
  CONSTRAINT delivery_tracking_pkey PRIMARY KEY (tracking_id)
);

CREATE TABLE demand_forecast (
  forecast_id integer NOT NULL DEFAULT nextval('demand_forecast_forecast_id_seq'::regclass),
  product_id integer NOT NULL,
  forecast_date date NOT NULL,
  predicted_demand integer,
  predicted_stockout_days integer,
  recommend_reorder_qty integer,
  confidence_score numeric,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT demand_forecast_pkey PRIMARY KEY (forecast_id)
);

CREATE TABLE forecast_features (
  feature_id integer NOT NULL DEFAULT nextval('forecast_features_feature_id_seq'::regclass),
  product_id integer NOT NULL,
  feature_date date NOT NULL,
  sales_velocity numeric,
  current_stock integer,
  reorder_level integer,
  day_of_week integer,
  month integer,
  rolling_7_days_sales integer,
  rolling_30_days_sales integer,
  CONSTRAINT forecast_features_pkey PRIMARY KEY (feature_id)
);

CREATE TABLE goods_receipts (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_id uuid NOT NULL,
  po_line_id uuid NOT NULL,
  quantity_received numeric NOT NULL,
  received_by uuid NOT NULL,
  received_date date NOT NULL DEFAULT CURRENT_DATE,
  notes text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  quantity_accepted numeric DEFAULT 0,
  is_over_receipt boolean NOT NULL DEFAULT false,
  condition text,
  damaged_qty numeric NOT NULL DEFAULT '0'::numeric,
  wrong_brand boolean NOT NULL DEFAULT false,
  rating smallint,
  review_comments text,
  CONSTRAINT goods_receipts_condition_check CHECK (condition IS NULL OR (condition = ANY (ARRAY['good'::text, 'partially_damaged'::text, 'damaged'::text]))),
  CONSTRAINT goods_receipts_damaged_qty_check CHECK (damaged_qty >= 0::numeric),
  CONSTRAINT goods_receipts_quantity_received_check CHECK (quantity_received > 0::numeric),
  CONSTRAINT goods_receipts_rating_check CHECK (rating IS NULL OR rating >= 1 AND rating <= 5),
  CONSTRAINT goods_receipts_pkey PRIMARY KEY (id)
);

CREATE TABLE inventory (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  sku text NOT NULL,
  product_name text NOT NULL,
  quantity_on_hand numeric NOT NULL DEFAULT 0,
  location text,
  last_receipt_id uuid,
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  reorder_point integer NOT NULL DEFAULT 0,
  CONSTRAINT inventory_pkey PRIMARY KEY (id),
  CONSTRAINT inventory_sku_key UNIQUE (sku)
);

CREATE TABLE inventory_batches (
  batch_id integer NOT NULL DEFAULT nextval('inventory_batches_batch_id_seq'::regclass),
  product_id integer,
  batch_number character varying NOT NULL,
  expiry_date date,
  manufacturing_date date,
  purchase_order_id integer,
  supplier_id integer,
  quantity_received integer NOT NULL,
  quantity_available integer NOT NULL,
  unit_cost numeric,
  received_date date,
  status character varying DEFAULT 'active'::character varying,
  CONSTRAINT inventory_batches_pkey PRIMARY KEY (batch_id)
);

CREATE TABLE inventory_opportunities (
  opportunity_id integer NOT NULL DEFAULT nextval('inventory_opportunities_opportunity_id_seq'::regclass),
  insights_id integer NOT NULL,
  product_name character varying,
  inventory_status character varying,
  recommendation_qty integer,
  priority character varying,
  estimated_demand_increase numeric,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT inventory_opportunities_pkey PRIMARY KEY (opportunity_id)
);

CREATE TABLE invoice_line_items (
  line_id integer NOT NULL DEFAULT nextval('invoice_line_items_line_id_seq'::regclass),
  invoice_id integer NOT NULL,
  product_id integer,
  batch_number character varying,
  manufacturing_date date,
  expiry_date date,
  quantity numeric NOT NULL,
  unit_cost numeric,
  is_validated boolean DEFAULT false,
  item_name text,
  hsn_code text,
  line_number integer,
  amount numeric,
  confidence numeric,
  needs_review boolean NOT NULL DEFAULT false,
  auto_fixed boolean NOT NULL DEFAULT false,
  fix_note text,
  po_line_id uuid,
  po_quantity numeric,
  received_quantity numeric,
  po_rate numeric,
  match_status text NOT NULL DEFAULT 'not_matched'::text,
  match_note text,
  CONSTRAINT invoice_line_items_match_status_check CHECK (match_status = ANY (ARRAY['not_matched'::text, 'matched'::text, 'qty_mismatch'::text, 'rate_mismatch'::text, 'not_on_po'::text, 'not_received'::text])),
  CONSTRAINT invoice_line_items_pkey PRIMARY KEY (line_id)
);

CREATE TABLE invoices (
  invoice_id integer NOT NULL DEFAULT nextval('invoices_invoice_id_seq'::regclass),
  po_id integer,
  supplier_id integer NOT NULL,
  invoice_number character varying,
  invoice_date date,
  file_path character varying,
  ocr_status ocr_status DEFAULT 'pending'::ocr_status,
  total_amount numeric,
  uploaded_at timestamp without time zone DEFAULT now(),
  validated_by integer,
  validated_at timestamp without time zone,
  purchase_order_id uuid,
  po_number_on_bill text,
  due_date date,
  supplier_gstin text,
  payment_mode text,
  subtotal numeric,
  discount_total numeric,
  tax_total numeric,
  grand_total numeric,
  totals_verified boolean NOT NULL DEFAULT false,
  match_status text NOT NULL DEFAULT 'not_matched'::text,
  matched_at timestamp with time zone,
  match_note text,
  payment_status text NOT NULL DEFAULT 'processing'::text,
  CONSTRAINT invoices_match_status_check CHECK (match_status = ANY (ARRAY['not_matched'::text, 'matched'::text, 'mismatch'::text, 'needs_review'::text])),
  CONSTRAINT invoices_payment_status_check CHECK (payment_status = ANY (ARRAY['processing'::text, 'pending'::text, 'paid'::text])),
  CONSTRAINT invoices_pkey PRIMARY KEY (invoice_id)
);

CREATE TABLE item_master (
  product_id integer NOT NULL DEFAULT nextval('item_master_product_id_seq'::regclass),
  sku character varying NOT NULL,
  barcode character varying,
  product_name character varying NOT NULL,
  category character varying,
  brand character varying,
  unit_of_measure character varying,
  selling_price numeric,
  reorder_level integer,
  status character varying DEFAULT 'active'::character varying,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT item_master_pkey PRIMARY KEY (product_id),
  CONSTRAINT item_master_sku_key UNIQUE (sku)
);

CREATE TABLE payments (
  payment_id integer NOT NULL DEFAULT nextval('payments_payment_id_seq'::regclass),
  order_id integer NOT NULL,
  amount numeric NOT NULL,
  payment_method payment_method NOT NULL,
  payment_status payment_status DEFAULT 'pending'::payment_status,
  transaction_ref character varying,
  paid_at timestamp without time zone,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT payments_pkey PRIMARY KEY (payment_id)
);

CREATE TABLE po_dispatch_attempts (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_id uuid NOT NULL,
  supplier_id integer NOT NULL,
  rank smallint NOT NULL,
  sent_at timestamp with time zone,
  deadline_at timestamp with time zone,
  reminder_sent_at timestamp with time zone,
  outcome text NOT NULL DEFAULT 'pending'::text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT po_dispatch_attempts_outcome_check CHECK (outcome = ANY (ARRAY['pending'::text, 'confirmed'::text, 'declined'::text, 'timeout'::text, 'cancelled'::text])),
  CONSTRAINT po_dispatch_attempts_rank_check CHECK (rank >= 1 AND rank <= 3),
  CONSTRAINT po_dispatch_attempts_pkey PRIMARY KEY (id)
);

CREATE TABLE po_lines (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_id uuid NOT NULL,
  line_number integer NOT NULL,
  item_description text NOT NULL,
  quantity numeric NOT NULL,
  unit_price numeric NOT NULL,
  line_total numeric GENERATED ALWAYS AS ((quantity * unit_price)) STORED,
  received_quantity numeric DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  product_id integer,
  CONSTRAINT po_lines_quantity_check CHECK (quantity > 0::numeric),
  CONSTRAINT po_lines_unit_price_check CHECK (unit_price >= 0::numeric),
  CONSTRAINT po_lines_pkey PRIMARY KEY (id)
);

CREATE TABLE procurement_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_number text NOT NULL,
  title text NOT NULL,
  description text,
  requested_by uuid,
  vendor_id uuid,
  status text NOT NULL DEFAULT 'draft'::text,
  total_estimate numeric DEFAULT 0,
  required_date date,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  product_name text,
  quantity numeric,
  priority text NOT NULL DEFAULT 'medium'::text,
  location text,
  reason text,
  approved_by uuid,
  approved_at timestamp with time zone,
  product_id integer,
  supplier_id integer,
  request_type text NOT NULL DEFAULT 'reorder'::text,
  source_recommendation_id integer,
  source_opportunity_id integer,
  category text,
  brand text,
  unit_of_measure text,
  CONSTRAINT procurement_requests_priority_check CHECK (priority = ANY (ARRAY['low'::text, 'medium'::text, 'high'::text, 'urgent'::text])),
  CONSTRAINT procurement_requests_request_type_check CHECK (request_type = ANY (ARRAY['reorder'::text, 'new_item'::text])),
  CONSTRAINT procurement_requests_status_check CHECK (status = ANY (ARRAY['draft'::text, 'pending'::text, 'approved'::text, 'rejected'::text, 'fulfilled'::text])),
  CONSTRAINT procurement_requests_pkey PRIMARY KEY (id),
  CONSTRAINT procurement_requests_request_number_key UNIQUE (request_number)
);

CREATE TABLE procurement_shortlists (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  supplier_id integer NOT NULL,
  rank smallint NOT NULL,
  scores jsonb,
  source text NOT NULL DEFAULT 'manual'::text,
  status text NOT NULL DEFAULT 'proposed'::text,
  notes text,
  created_by uuid,
  approved_by uuid,
  approved_at timestamp with time zone,
  decision_comment text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT procurement_shortlists_rank_check CHECK (rank >= 1 AND rank <= 3),
  CONSTRAINT procurement_shortlists_source_check CHECK (source = ANY (ARRAY['ai'::text, 'manual'::text])),
  CONSTRAINT procurement_shortlists_status_check CHECK (status = ANY (ARRAY['proposed'::text, 'approved'::text, 'rejected'::text])),
  CONSTRAINT procurement_shortlists_pkey PRIMARY KEY (id),
  CONSTRAINT procurement_shortlists_request_rank_key UNIQUE (request_id, rank),
  CONSTRAINT procurement_shortlists_request_supplier_key UNIQUE (request_id, supplier_id)
);

CREATE TABLE purchase_order_items (
  po_item_id integer NOT NULL DEFAULT nextval('purchase_order_items_po_item_id_seq'::regclass),
  po_id integer NOT NULL,
  product_id integer NOT NULL,
  quantity integer NOT NULL,
  unit_price numeric NOT NULL,
  CONSTRAINT purchase_order_items_pkey PRIMARY KEY (po_item_id)
);

CREATE TABLE purchase_orders (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_number text NOT NULL,
  procurement_request_id uuid,
  vendor_id uuid,
  status text NOT NULL DEFAULT 'draft'::text,
  total_amount numeric DEFAULT 0,
  order_date date NOT NULL DEFAULT CURRENT_DATE,
  expected_delivery date,
  created_by uuid,
  approved_by uuid,
  approved_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  vendor_confirmed_at timestamp with time zone,
  vendor_confirmation_status text NOT NULL DEFAULT 'pending'::text,
  cancellation_reason text,
  created_via text NOT NULL DEFAULT 'manual'::text,
  supplier_id integer,
  CONSTRAINT purchase_orders_status_check CHECK (status = ANY (ARRAY['draft'::text, 'sent'::text, 'partially_received'::text, 'received'::text, 'closed'::text, 'cancelled'::text, 'pending_approval'::text, 'approved'::text, 'confirmed'::text, 'declined'::text, 'dispatched'::text, 'out_for_delivery'::text, 'delivered'::text])),
  CONSTRAINT purchase_orders_vendor_confirmation_status_check CHECK (vendor_confirmation_status = ANY (ARRAY['pending'::text, 'confirmed'::text, 'rejected'::text])),
  CONSTRAINT purchase_orders_pkey PRIMARY KEY (id),
  CONSTRAINT purchase_orders_po_number_key UNIQUE (po_number)
);

CREATE TABLE sales_order (
  sale_id integer NOT NULL DEFAULT nextval('sales_order_sale_id_seq'::regclass),
  order_id integer NOT NULL,
  product_id integer NOT NULL,
  qty_sold integer NOT NULL,
  unit_price numeric NOT NULL,
  tot_amt numeric,
  sale_date timestamp without time zone DEFAULT now(),
  store_location character varying,
  CONSTRAINT sales_order_pkey PRIMARY KEY (sale_id)
);

CREATE TABLE stock_ledger (
  ledger_id integer NOT NULL DEFAULT nextval('stock_ledger_ledger_id_seq'::regclass),
  product_id integer NOT NULL,
  transaction_type character varying NOT NULL,
  qty integer NOT NULL,
  current_stock integer NOT NULL,
  batch_number character varying,
  transaction_date timestamp without time zone DEFAULT now(),
  reference_id integer,
  remarks text,
  CONSTRAINT stock_ledger_pkey PRIMARY KEY (ledger_id)
);

CREATE TABLE supplier_order_history (
  history_id integer NOT NULL DEFAULT nextval('supplier_order_history_history_id_seq'::regclass),
  supplier_id integer NOT NULL,
  po_id integer,
  product_id integer NOT NULL,
  order_date date NOT NULL,
  promised_delivery_date date NOT NULL,
  actual_delivery_date date,
  delay_days integer,
  on_time boolean,
  quantity integer NOT NULL,
  unit_price numeric,
  quality_issue boolean DEFAULT false,
  CONSTRAINT supplier_order_history_pkey PRIMARY KEY (history_id)
);

CREATE TABLE supplier_products (
  id integer NOT NULL DEFAULT nextval('supplier_products_id_seq'::regclass),
  supplier_id integer NOT NULL,
  product_id integer,
  product_name_raw character varying,
  quoted_price numeric,
  product_match_score product_match_score,
  source character varying,
  fetched_at timestamp without time zone DEFAULT now(),
  CONSTRAINT supplier_products_pkey PRIMARY KEY (id)
);

CREATE TABLE suppliers (
  supplier_id integer NOT NULL DEFAULT nextval('suppliers_supplier_id_seq'::regclass),
  name character varying NOT NULL,
  phone character varying,
  email character varying,
  address text,
  city character varying,
  latitude numeric,
  longitude numeric,
  website character varying,
  source supplier_source NOT NULL,
  rating numeric,
  is_previous_supplier boolean DEFAULT false,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT suppliers_pkey PRIMARY KEY (supplier_id)
);

CREATE TABLE trend_insights (
  insights_id integer NOT NULL DEFAULT nextval('trend_insights_insights_id_seq'::regclass),
  run_id integer NOT NULL,
  product_name character varying,
  category character varying,
  trend_score numeric,
  reason text,
  region character varying,
  source_summary text,
  created_at timestamp without time zone DEFAULT now(),
  CONSTRAINT trend_insights_pkey PRIMARY KEY (insights_id)
);

CREATE TABLE trend_search_runs (
  run_id integer NOT NULL DEFAULT nextval('trend_search_runs_run_id_seq'::regclass),
  started_at timestamp without time zone DEFAULT now(),
  completed_at timestamp without time zone,
  status character varying,
  trigger_type character varying,
  CONSTRAINT trend_search_runs_pkey PRIMARY KEY (run_id)
);

CREATE TABLE trend_source (
  source_id integer NOT NULL DEFAULT nextval('trend_source_source_id_seq'::regclass),
  run_id integer NOT NULL,
  source_name character varying,
  query text,
  search_region character varying,
  search_time timestamp without time zone DEFAULT now(),
  status character varying,
  CONSTRAINT trend_source_pkey PRIMARY KEY (source_id)
);

CREATE TABLE user_profiles (
  id uuid NOT NULL,
  role text NOT NULL DEFAULT 'buyer'::text,
  full_name text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT user_profiles_role_check CHECK (role = ANY (ARRAY['buyer'::text, 'manager'::text, 'admin'::text])),
  CONSTRAINT user_profiles_pkey PRIMARY KEY (id)
);

CREATE TABLE users (
  user_id integer NOT NULL DEFAULT nextval('users_user_id_seq'::regclass),
  name character varying NOT NULL,
  role user_role NOT NULL,
  created_at timestamp without time zone DEFAULT now(),
  email character varying,
  password_hash character varying,
  CONSTRAINT users_pkey PRIMARY KEY (user_id),
  CONSTRAINT users_email_key UNIQUE (email)
);

CREATE TABLE vendor_ai_scores (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  vendor_id uuid,
  price_score numeric,
  delivery_score numeric,
  reliability_score numeric,
  risk_score numeric NOT NULL,
  performance_score numeric,
  dimensions_scored integer NOT NULL,
  composite_score numeric NOT NULL,
  confidence numeric NOT NULL,
  evidence jsonb,
  rank integer,
  evaluated_at timestamp with time zone NOT NULL DEFAULT now(),
  supplier_id integer,
  CONSTRAINT vendor_ai_scores_pkey PRIMARY KEY (id)
);

CREATE TABLE vendor_evaluations (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  vendor_id uuid NOT NULL,
  evaluated_by uuid NOT NULL,
  quality_score integer NOT NULL,
  delivery_score integer NOT NULL,
  cost_score integer NOT NULL,
  overall_rating numeric GENERATED ALWAYS AS (((((quality_score + delivery_score) + cost_score))::numeric / 3.0)) STORED,
  comments text,
  evaluation_date date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT vendor_evaluations_cost_score_check CHECK (cost_score >= 1 AND cost_score <= 5),
  CONSTRAINT vendor_evaluations_delivery_score_check CHECK (delivery_score >= 1 AND delivery_score <= 5),
  CONSTRAINT vendor_evaluations_quality_score_check CHECK (quality_score >= 1 AND quality_score <= 5),
  CONSTRAINT vendor_evaluations_pkey PRIMARY KEY (id)
);

CREATE TABLE vendor_quotes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  vendor_id uuid,
  quoted_price numeric NOT NULL,
  quoted_by uuid,
  quoted_at timestamp with time zone NOT NULL DEFAULT now(),
  supplier_id integer,
  CONSTRAINT vendor_quotes_quoted_price_check CHECK (quoted_price >= 0::numeric),
  CONSTRAINT vendor_quotes_pkey PRIMARY KEY (id),
  CONSTRAINT vendor_quotes_request_id_vendor_id_key UNIQUE (request_id, vendor_id)
);

CREATE TABLE vendor_responses (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_id uuid NOT NULL,
  supplier_id integer NOT NULL,
  channel text NOT NULL,
  raw_text text,
  intent text NOT NULL,
  counter_price numeric,
  counter_qty numeric,
  confidence numeric,
  handled_by uuid,
  handled_at timestamp with time zone,
  received_at timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT vendor_responses_channel_check CHECK (channel = ANY (ARRAY['button'::text, 'email'::text, 'manual'::text])),
  CONSTRAINT vendor_responses_confidence_check CHECK (confidence IS NULL OR confidence >= 0::numeric AND confidence <= 1::numeric),
  CONSTRAINT vendor_responses_counter_price_check CHECK (counter_price IS NULL OR counter_price >= 0::numeric),
  CONSTRAINT vendor_responses_counter_qty_check CHECK (counter_qty IS NULL OR counter_qty > 0::numeric),
  CONSTRAINT vendor_responses_intent_check CHECK (intent = ANY (ARRAY['confirm'::text, 'decline'::text, 'counter'::text, 'partial'::text, 'question'::text])),
  CONSTRAINT vendor_responses_pkey PRIMARY KEY (id)
);

CREATE TABLE vendors (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  source_type text NOT NULL DEFAULT 'existing'::text,
  email text,
  phone text,
  address text,
  tax_id text,
  payment_terms text,
  rating numeric DEFAULT 0,
  status text NOT NULL DEFAULT 'active'::text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  is_verified boolean NOT NULL DEFAULT false,
  CONSTRAINT vendors_rating_check CHECK (rating >= 0::numeric AND rating <= 5::numeric),
  CONSTRAINT vendors_source_type_check CHECK (source_type = ANY (ARRAY['existing'::text, 'new'::text])),
  CONSTRAINT vendors_status_check CHECK (status = ANY (ARRAY['active'::text, 'inactive'::text, 'blacklisted'::text])),
  CONSTRAINT vendors_pkey PRIMARY KEY (id)
);

ALTER TABLE ai_chat_logs ADD CONSTRAINT ai_chat_logs_user_id_users_user_id_fk FOREIGN KEY (user_id) REFERENCES users(user_id);
ALTER TABLE ai_recommendations ADD CONSTRAINT ai_recommendations_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE audit_log ADD CONSTRAINT audit_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES user_profiles(id);
ALTER TABLE delivery_tracking ADD CONSTRAINT delivery_tracking_driver_id_delivery_partners_partner_id_fk FOREIGN KEY (driver_id) REFERENCES delivery_partners(partner_id);
ALTER TABLE demand_forecast ADD CONSTRAINT demand_forecast_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE forecast_features ADD CONSTRAINT forecast_features_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE goods_receipts ADD CONSTRAINT goods_receipts_po_id_fkey FOREIGN KEY (po_id) REFERENCES purchase_orders(id);
ALTER TABLE goods_receipts ADD CONSTRAINT goods_receipts_po_line_id_fkey FOREIGN KEY (po_line_id) REFERENCES po_lines(id);
ALTER TABLE goods_receipts ADD CONSTRAINT goods_receipts_received_by_fkey FOREIGN KEY (received_by) REFERENCES user_profiles(id);
ALTER TABLE inventory ADD CONSTRAINT inventory_last_receipt_id_fkey FOREIGN KEY (last_receipt_id) REFERENCES goods_receipts(id);
ALTER TABLE inventory_batches ADD CONSTRAINT inventory_batches_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE inventory_batches ADD CONSTRAINT inventory_batches_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id);
ALTER TABLE inventory_opportunities ADD CONSTRAINT inventory_opportunities_insights_id_fkey FOREIGN KEY (insights_id) REFERENCES trend_insights(insights_id);
ALTER TABLE invoice_line_items ADD CONSTRAINT invoice_line_items_invoice_id_invoices_invoice_id_fk FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id);
ALTER TABLE invoice_line_items ADD CONSTRAINT invoice_line_items_po_line_id_fkey FOREIGN KEY (po_line_id) REFERENCES po_lines(id) ON DELETE RESTRICT;
ALTER TABLE invoice_line_items ADD CONSTRAINT invoice_line_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE invoices ADD CONSTRAINT invoices_purchase_order_id_fkey FOREIGN KEY (purchase_order_id) REFERENCES purchase_orders(id) ON DELETE RESTRICT;
ALTER TABLE invoices ADD CONSTRAINT invoices_supplier_id_suppliers_supplier_id_fk FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id);
ALTER TABLE invoices ADD CONSTRAINT invoices_validated_by_users_user_id_fk FOREIGN KEY (validated_by) REFERENCES users(user_id);
ALTER TABLE po_dispatch_attempts ADD CONSTRAINT po_dispatch_attempts_po_id_fkey FOREIGN KEY (po_id) REFERENCES purchase_orders(id) ON DELETE CASCADE;
ALTER TABLE po_dispatch_attempts ADD CONSTRAINT po_dispatch_attempts_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE po_lines ADD CONSTRAINT po_lines_po_id_fkey FOREIGN KEY (po_id) REFERENCES purchase_orders(id) ON DELETE CASCADE;
ALTER TABLE po_lines ADD CONSTRAINT po_lines_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id) ON DELETE RESTRICT;
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES user_profiles(id);
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id) ON DELETE RESTRICT;
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES user_profiles(id);
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_source_opportunity_id_fkey FOREIGN KEY (source_opportunity_id) REFERENCES inventory_opportunities(opportunity_id) ON DELETE SET NULL;
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_source_recommendation_id_fkey FOREIGN KEY (source_recommendation_id) REFERENCES ai_recommendations(recommend_id) ON DELETE SET NULL;
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE procurement_requests ADD CONSTRAINT procurement_requests_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES vendors(id);
ALTER TABLE procurement_shortlists ADD CONSTRAINT procurement_shortlists_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES user_profiles(id);
ALTER TABLE procurement_shortlists ADD CONSTRAINT procurement_shortlists_created_by_fkey FOREIGN KEY (created_by) REFERENCES user_profiles(id);
ALTER TABLE procurement_shortlists ADD CONSTRAINT procurement_shortlists_request_id_fkey FOREIGN KEY (request_id) REFERENCES procurement_requests(id) ON DELETE CASCADE;
ALTER TABLE procurement_shortlists ADD CONSTRAINT procurement_shortlists_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE purchase_order_items ADD CONSTRAINT purchase_order_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE purchase_orders ADD CONSTRAINT purchase_orders_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES user_profiles(id);
ALTER TABLE purchase_orders ADD CONSTRAINT purchase_orders_created_by_fkey FOREIGN KEY (created_by) REFERENCES user_profiles(id);
ALTER TABLE purchase_orders ADD CONSTRAINT purchase_orders_procurement_request_id_fkey FOREIGN KEY (procurement_request_id) REFERENCES procurement_requests(id);
ALTER TABLE purchase_orders ADD CONSTRAINT purchase_orders_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE purchase_orders ADD CONSTRAINT purchase_orders_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES vendors(id);
ALTER TABLE sales_order ADD CONSTRAINT sales_order_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE stock_ledger ADD CONSTRAINT stock_ledger_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE supplier_order_history ADD CONSTRAINT supplier_order_history_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE supplier_order_history ADD CONSTRAINT supplier_order_history_supplier_id_suppliers_supplier_id_fk FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id);
ALTER TABLE supplier_products ADD CONSTRAINT supplier_products_product_id_fkey FOREIGN KEY (product_id) REFERENCES item_master(product_id);
ALTER TABLE supplier_products ADD CONSTRAINT supplier_products_supplier_id_suppliers_supplier_id_fk FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id);
ALTER TABLE trend_insights ADD CONSTRAINT trend_insights_run_id_fkey FOREIGN KEY (run_id) REFERENCES trend_search_runs(run_id);
ALTER TABLE trend_source ADD CONSTRAINT trend_source_run_id_fkey FOREIGN KEY (run_id) REFERENCES trend_search_runs(run_id);
ALTER TABLE user_profiles ADD CONSTRAINT user_profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE vendor_ai_scores ADD CONSTRAINT vendor_ai_scores_request_id_fkey FOREIGN KEY (request_id) REFERENCES procurement_requests(id) ON DELETE CASCADE;
ALTER TABLE vendor_ai_scores ADD CONSTRAINT vendor_ai_scores_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE vendor_ai_scores ADD CONSTRAINT vendor_ai_scores_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES vendors(id);
ALTER TABLE vendor_evaluations ADD CONSTRAINT vendor_evaluations_evaluated_by_fkey FOREIGN KEY (evaluated_by) REFERENCES user_profiles(id);
ALTER TABLE vendor_evaluations ADD CONSTRAINT vendor_evaluations_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES vendors(id);
ALTER TABLE vendor_quotes ADD CONSTRAINT vendor_quotes_quoted_by_fkey FOREIGN KEY (quoted_by) REFERENCES user_profiles(id);
ALTER TABLE vendor_quotes ADD CONSTRAINT vendor_quotes_request_id_fkey FOREIGN KEY (request_id) REFERENCES procurement_requests(id) ON DELETE CASCADE;
ALTER TABLE vendor_quotes ADD CONSTRAINT vendor_quotes_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;
ALTER TABLE vendor_quotes ADD CONSTRAINT vendor_quotes_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES vendors(id);
ALTER TABLE vendor_responses ADD CONSTRAINT vendor_responses_handled_by_fkey FOREIGN KEY (handled_by) REFERENCES user_profiles(id);
ALTER TABLE vendor_responses ADD CONSTRAINT vendor_responses_po_id_fkey FOREIGN KEY (po_id) REFERENCES purchase_orders(id) ON DELETE CASCADE;
ALTER TABLE vendor_responses ADD CONSTRAINT vendor_responses_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id) ON DELETE RESTRICT;

-- Tie each sequence to its column so it is dropped with the table.
ALTER SEQUENCE activity_log_log_id_seq OWNED BY activity_log.log_id;
ALTER SEQUENCE ai_chat_logs_log_id_seq OWNED BY ai_chat_logs.log_id;
ALTER SEQUENCE ai_recommendations_recommend_id_seq OWNED BY ai_recommendations.recommend_id;
ALTER SEQUENCE customers_customer_id_seq OWNED BY customers.customer_id;
ALTER SEQUENCE delivery_partners_partner_id_seq OWNED BY delivery_partners.partner_id;
ALTER SEQUENCE delivery_tracking_tracking_id_seq OWNED BY delivery_tracking.tracking_id;
ALTER SEQUENCE demand_forecast_forecast_id_seq OWNED BY demand_forecast.forecast_id;
ALTER SEQUENCE forecast_features_feature_id_seq OWNED BY forecast_features.feature_id;
ALTER SEQUENCE inventory_batches_batch_id_seq OWNED BY inventory_batches.batch_id;
ALTER SEQUENCE inventory_opportunities_opportunity_id_seq OWNED BY inventory_opportunities.opportunity_id;
ALTER SEQUENCE invoice_line_items_line_id_seq OWNED BY invoice_line_items.line_id;
ALTER SEQUENCE invoices_invoice_id_seq OWNED BY invoices.invoice_id;
ALTER SEQUENCE item_master_product_id_seq OWNED BY item_master.product_id;
ALTER SEQUENCE payments_payment_id_seq OWNED BY payments.payment_id;
ALTER SEQUENCE purchase_order_items_po_item_id_seq OWNED BY purchase_order_items.po_item_id;
ALTER SEQUENCE sales_order_sale_id_seq OWNED BY sales_order.sale_id;
ALTER SEQUENCE stock_ledger_ledger_id_seq OWNED BY stock_ledger.ledger_id;
ALTER SEQUENCE supplier_order_history_history_id_seq OWNED BY supplier_order_history.history_id;
ALTER SEQUENCE supplier_products_id_seq OWNED BY supplier_products.id;
ALTER SEQUENCE suppliers_supplier_id_seq OWNED BY suppliers.supplier_id;
ALTER SEQUENCE trend_insights_insights_id_seq OWNED BY trend_insights.insights_id;
ALTER SEQUENCE trend_search_runs_run_id_seq OWNED BY trend_search_runs.run_id;
ALTER SEQUENCE trend_source_source_id_seq OWNED BY trend_source.source_id;
ALTER SEQUENCE users_user_id_seq OWNED BY users.user_id;
