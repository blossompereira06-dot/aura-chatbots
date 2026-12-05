=============================================================================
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
-- =============================================================================
-- AURA ERP: supermarket demo seed (Varca, Goa)
--
-- !! NOT RUN. For the DB owner to review and apply, if wanted.             !!
-- !! It writes to teammates' tables (item_master, suppliers,               !!
-- !! supplier_products, supplier_order_history); get their OK first.       !!
--
-- Uses ONLY existing live columns and enum values (docs/schema/live_schema.md):
--   supplier_source       = existing | discovered
--   product_match_score   = high | medium | low
-- No new columns. Safe to re-run: every insert skips rows that already exist
-- (item_master by sku; suppliers by name; supplier_products by
-- supplier+product; history by supplier+product+order_date).
-- Foreign keys are resolved by natural key (sku / supplier name), never by
-- hard-coded ids. delay_days and on_time are computed from the dates.
--
-- Distributors are FICTIONAL. Phones are NULL and emails use the reserved
-- .example domain, so nothing can reach a real business.
--
-- Prices in INR. Selling price ~ MRP; quoted (wholesale) price per unit.
-- History quantities are whole cases (e.g. 24 / 48 / 96 units, 20-bag lots).
--
-- Distributor profiles (for ranking + red/green flags):
--   Salcete FMCG Distributors (Margao)  reliable: always on time, no issues
--   Varca Wholesale Traders (Varca)     cheapest, but 4 of 8 deliveries damaged
--   Colva Agencies (Colva)              often late (2–5 days), good quality
--   Navelim Supply Co. (Navelim)        improving: late/damaged early, on time lately
--   Verna Trade Links (Verna)           thin history: 1 delivery, newly discovered
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Products: item_master
--    (sku, barcode, product_name, category, brand, unit_of_measure,
--     selling_price, reorder_level, status)
-- -----------------------------------------------------------------------------
INSERT INTO item_master (sku, barcode, product_name, category, brand, unit_of_measure, selling_price, reorder_level, status)
VALUES
  ('GOA-COLGATE-ST-200G',  NULL, 'Colgate Strong Teeth Toothpaste 200g', 'Personal Care', 'Colgate',    'pcs',  118.00,  48, 'active'),
  ('GOA-AASHIRVAAD-ATTA-5KG', NULL, 'Aashirvaad Shudh Chakki Atta 5kg', 'Staples',       'Aashirvaad', 'bag',  285.00,  20, 'active'),
  ('GOA-AMUL-BUTTER-500G', NULL, 'Amul Butter 500g',                     'Dairy',         'Amul',       'pcs',  285.00,  24, 'active'),
  ('GOA-MAGGI-12PK',       NULL, 'Maggi 2-Minute Noodles 12-pack',       'Packaged Food', 'Maggi',      'pack', 168.00,  40, 'active'),
  ('GOA-TATA-SALT-1KG',    NULL, 'Tata Salt 1kg',                        'Staples',       'Tata',       'pcs',   28.00, 100, 'active'),
  ('GOA-FORTUNE-SUN-1L',   NULL, 'Fortune Sunflower Oil 1L',             'Edible Oil',    'Fortune',    'pcs',  165.00,  48, 'active'),
  ('GOA-SURF-EW-1KG',      NULL, 'Surf Excel Easy Wash 1kg',             'Home Care',     'Surf Excel', 'pcs',  140.00,  36, 'active'),
  ('GOA-PARLEG-800G',      NULL, 'Parle-G Biscuits 800g',                'Snacks',        'Parle',      'pcs',   90.00,  48, 'active')
ON CONFLICT (sku) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 2. Distributors: suppliers
--    (name, phone, email, address, city, latitude, longitude, website,
--     source, rating, is_previous_supplier)
--    Varca reference point ~ (15.2320, 73.9437).
-- -----------------------------------------------------------------------------
INSERT INTO suppliers (name, phone, email, address, city, latitude, longitude, website, source, rating, is_previous_supplier)
SELECT v.name, NULL, v.email, v.address, v.city, v.lat, v.lng, NULL, v.source::supplier_source, v.rating, v.prev
FROM (VALUES
  ('Salcete FMCG Distributors', 'orders@salcete-fmcg.example',     'Station Road, Margao, Goa',         'Margao',  15.2832, 73.9862, 'existing',   4.6, true),
  ('Varca Wholesale Traders',   'sales@varca-wholesale.example',   'Varca Village Road, Varca, Goa',    'Varca',   15.2295, 73.9420, 'existing',   3.4, true),
  ('Colva Agencies',            'orders@colva-agencies.example',   'Colva Beach Road, Colva, Goa',      'Colva',   15.2799, 73.9227, 'existing',   3.6, true),
  ('Navelim Supply Co.',        'supply@navelim-supply.example',   'Navelim Main Road, Navelim, Goa',   'Navelim', 15.2626, 73.9723, 'existing',   3.9, true),
  ('Verna Trade Links',         'hello@verna-tradelinks.example',  'Verna Industrial Estate, Verna, Goa','Verna',  15.3637, 73.9436, 'discovered', NULL, false)
) AS v(name, email, address, city, lat, lng, source, rating, prev)
WHERE NOT EXISTS (SELECT 1 FROM suppliers s WHERE s.name = v.name);

-- -----------------------------------------------------------------------------
-- 3. Who sells what, at what wholesale price: supplier_products
--    (supplier_id, product_id, product_name_raw, quoted_price,
--     product_match_score, source, fetched_at)
--    Varca cheapest; Verna slightly dearest; Colva has no butter/detergent;
--    Navelim has no oil.
-- -----------------------------------------------------------------------------
INSERT INTO supplier_products (supplier_id, product_id, product_name_raw, quoted_price, product_match_score, source, fetched_at)
SELECT s.supplier_id, p.product_id, v.raw_name, v.price, 'high'::product_match_score, 'seed', now()
FROM (VALUES
  -- Salcete FMCG Distributors
  ('Salcete FMCG Distributors', 'GOA-COLGATE-ST-200G',      'Colgate Strong Teeth 200g (case of 48)',  101.00),
  ('Salcete FMCG Distributors', 'GOA-AASHIRVAAD-ATTA-5KG',  'Aashirvaad Atta 5kg (lot of 20 bags)',    248.00),
  ('Salcete FMCG Distributors', 'GOA-AMUL-BUTTER-500G',     'Amul Butter 500g (case of 24)',           252.00),
  ('Salcete FMCG Distributors', 'GOA-MAGGI-12PK',           'Maggi Noodles 12-pack (case of 48)',      146.00),
  ('Salcete FMCG Distributors', 'GOA-TATA-SALT-1KG',        'Tata Salt 1kg (case of 96)',               23.50),
  ('Salcete FMCG Distributors', 'GOA-FORTUNE-SUN-1L',       'Fortune Sunflower 1L (case of 48)',       142.00),
  ('Salcete FMCG Distributors', 'GOA-SURF-EW-1KG',          'Surf Excel Easy Wash 1kg (case of 36)',   121.00),
  ('Salcete FMCG Distributors', 'GOA-PARLEG-800G',          'Parle-G 800g (case of 48)',                78.00),
  -- Varca Wholesale Traders (cheapest)
  ('Varca Wholesale Traders',   'GOA-COLGATE-ST-200G',      'Colgate Strong 200g x48',                  95.00),
  ('Varca Wholesale Traders',   'GOA-AASHIRVAAD-ATTA-5KG',  'Ashirvad atta 5 kg x20',                  236.00),
  ('Varca Wholesale Traders',   'GOA-AMUL-BUTTER-500G',     'Amul butter 500g x24',                    245.00),
  ('Varca Wholesale Traders',   'GOA-MAGGI-12PK',           'Maggi 12pk x48',                          139.00),
  ('Varca Wholesale Traders',   'GOA-TATA-SALT-1KG',        'Tata salt 1kg x96',                        22.00),
  ('Varca Wholesale Traders',   'GOA-FORTUNE-SUN-1L',       'Fortune sunflower 1L x48',                135.00),
  ('Varca Wholesale Traders',   'GOA-SURF-EW-1KG',          'Surf excel 1kg x36',                      114.00),
  ('Varca Wholesale Traders',   'GOA-PARLEG-800G',          'Parle G 800g x48',                         74.00),
  -- Colva Agencies (no butter, no detergent)
  ('Colva Agencies',            'GOA-COLGATE-ST-200G',      'Colgate Strong Teeth 200g (48)',           99.00),
  ('Colva Agencies',            'GOA-AASHIRVAAD-ATTA-5KG',  'Aashirvaad Shudh Chakki Atta 5kg (20)',   244.00),
  ('Colva Agencies',            'GOA-MAGGI-12PK',           'Maggi 2-Minute 12-pack (48)',             143.00),
  ('Colva Agencies',            'GOA-TATA-SALT-1KG',        'Tata Salt 1kg (96)',                       23.00),
  ('Colva Agencies',            'GOA-FORTUNE-SUN-1L',       'Fortune Sunflower Oil 1L (48)',           140.00),
  ('Colva Agencies',            'GOA-PARLEG-800G',          'Parle-G 800g (48)',                        76.00),
  -- Navelim Supply Co. (no oil)
  ('Navelim Supply Co.',        'GOA-COLGATE-ST-200G',      'Colgate Strong Teeth 200g',               100.00),
  ('Navelim Supply Co.',        'GOA-AASHIRVAAD-ATTA-5KG',  'Aashirvaad Atta 5kg',                     246.00),
  ('Navelim Supply Co.',        'GOA-AMUL-BUTTER-500G',     'Amul Butter 500g',                        250.00),
  ('Navelim Supply Co.',        'GOA-MAGGI-12PK',           'Maggi Noodles 12-pack',                   145.00),
  ('Navelim Supply Co.',        'GOA-TATA-SALT-1KG',        'Tata Salt 1kg',                            23.50),
  ('Navelim Supply Co.',        'GOA-SURF-EW-1KG',          'Surf Excel Easy Wash 1kg',                119.00),
  ('Navelim Supply Co.',        'GOA-PARLEG-800G',          'Parle-G 800g',                             77.00),
  -- Verna Trade Links (slightly dearest, newly discovered)
  ('Verna Trade Links',         'GOA-COLGATE-ST-200G',      'Colgate Strong Teeth Toothpaste 200g',    103.00),
  ('Verna Trade Links',         'GOA-AASHIRVAAD-ATTA-5KG',  'Aashirvaad Shudh Chakki Atta 5kg',        250.00),
  ('Verna Trade Links',         'GOA-AMUL-BUTTER-500G',     'Amul Butter 500g',                        255.00),
  ('Verna Trade Links',         'GOA-MAGGI-12PK',           'Maggi 2-Minute Noodles 12-pack',          147.00),
  ('Verna Trade Links',         'GOA-TATA-SALT-1KG',        'Tata Salt 1kg',                            24.00),
  ('Verna Trade Links',         'GOA-FORTUNE-SUN-1L',       'Fortune Sunflower Oil 1L',                144.00),
  ('Verna Trade Links',         'GOA-SURF-EW-1KG',          'Surf Excel Easy Wash 1kg',                123.00),
  ('Verna Trade Links',         'GOA-PARLEG-800G',          'Parle-G Biscuits 800g',                    79.00)
) AS v(supplier_name, sku, raw_name, price)
JOIN suppliers s   ON s.name = v.supplier_name
JOIN item_master p ON p.sku  = v.sku
WHERE NOT EXISTS (
  SELECT 1 FROM supplier_products sp WHERE sp.supplier_id = s.supplier_id AND sp.product_id = p.product_id
);

-- -----------------------------------------------------------------------------
-- 4. Delivery history: supplier_order_history
--    (supplier_id, po_id, product_id, order_date, promised_delivery_date,
--     actual_delivery_date, delay_days, on_time, quantity, unit_price,
--     quality_issue)
--    po_id stays NULL (integer column; can't reference uuid purchase orders).
--    delay_days = actual - promised; on_time = delay_days <= 0.
-- -----------------------------------------------------------------------------
INSERT INTO supplier_order_history
  (supplier_id, po_id, product_id, order_date, promised_delivery_date, actual_delivery_date, delay_days, on_time, quantity, unit_price, quality_issue)
SELECT s.supplier_id, NULL, p.product_id, v.ordered, v.promised, v.actual,
       (v.actual - v.promised), (v.actual - v.promised) <= 0, v.qty, v.price, v.quality_issue
FROM (VALUES
  -- Salcete: reliable (8 deliveries, all on time or early, no issues)
  ('Salcete FMCG Distributors', 'GOA-COLGATE-ST-200G',     DATE '2026-08-04', DATE '2026-08-06', DATE '2026-08-06', 48, 100.00, false),
  ('Salcete FMCG Distributors', 'GOA-AASHIRVAAD-ATTA-5KG', DATE '2026-08-18', DATE '2026-08-20', DATE '2026-08-20', 20, 247.00, false),
  ('Salcete FMCG Distributors', 'GOA-AMUL-BUTTER-500G',    DATE '2026-09-01', DATE '2026-09-03', DATE '2026-09-02', 24, 251.00, false),
  ('Salcete FMCG Distributors', 'GOA-MAGGI-12PK',          DATE '2026-09-15', DATE '2026-09-17', DATE '2026-09-17', 48, 145.00, false),
  ('Salcete FMCG Distributors', 'GOA-TATA-SALT-1KG',       DATE '2026-10-01', DATE '2026-10-03', DATE '2026-10-03', 96,  23.50, false),
  ('Salcete FMCG Distributors', 'GOA-FORTUNE-SUN-1L',      DATE '2026-10-14', DATE '2026-10-16', DATE '2026-10-16', 48, 141.00, false),
  ('Salcete FMCG Distributors', 'GOA-SURF-EW-1KG',         DATE '2026-10-28', DATE '2026-10-30', DATE '2026-10-30', 36, 120.00, false),
  ('Salcete FMCG Distributors', 'GOA-PARLEG-800G',         DATE '2026-11-12', DATE '2026-11-14', DATE '2026-11-14', 48,  78.00, false),
  -- Varca: cheapest, mostly on time, but damaged goods in 4 of 8
  ('Varca Wholesale Traders',   'GOA-COLGATE-ST-200G',     DATE '2026-08-05', DATE '2026-08-06', DATE '2026-08-06', 48,  94.00, false),
  ('Varca Wholesale Traders',   'GOA-AASHIRVAAD-ATTA-5KG', DATE '2026-08-19', DATE '2026-08-20', DATE '2026-08-20', 20, 235.00, true),
  ('Varca Wholesale Traders',   'GOA-AMUL-BUTTER-500G',    DATE '2026-09-02', DATE '2026-09-03', DATE '2026-09-03', 24, 244.00, true),
  ('Varca Wholesale Traders',   'GOA-MAGGI-12PK',          DATE '2026-09-16', DATE '2026-09-17', DATE '2026-09-18', 48, 138.00, false),
  ('Varca Wholesale Traders',   'GOA-TATA-SALT-1KG',       DATE '2026-10-02', DATE '2026-10-03', DATE '2026-10-03', 96,  22.00, false),
  ('Varca Wholesale Traders',   'GOA-FORTUNE-SUN-1L',      DATE '2026-10-15', DATE '2026-10-16', DATE '2026-10-16', 48, 134.00, true),
  ('Varca Wholesale Traders',   'GOA-SURF-EW-1KG',         DATE '2026-10-29', DATE '2026-10-30', DATE '2026-10-30', 36, 113.00, false),
  ('Varca Wholesale Traders',   'GOA-PARLEG-800G',         DATE '2026-11-13', DATE '2026-11-14', DATE '2026-11-14', 48,  73.00, true),
  -- Colva: good quality, but late 6 of 8 (2–5 days)
  ('Colva Agencies',            'GOA-COLGATE-ST-200G',     DATE '2026-08-06', DATE '2026-08-08', DATE '2026-08-11', 48,  99.00, false),
  ('Colva Agencies',            'GOA-AASHIRVAAD-ATTA-5KG', DATE '2026-08-20', DATE '2026-08-22', DATE '2026-08-26', 20, 243.00, false),
  ('Colva Agencies',            'GOA-MAGGI-12PK',          DATE '2026-09-03', DATE '2026-09-05', DATE '2026-09-05', 48, 142.00, false),
  ('Colva Agencies',            'GOA-TATA-SALT-1KG',       DATE '2026-09-17', DATE '2026-09-19', DATE '2026-09-21', 96,  23.00, false),
  ('Colva Agencies',            'GOA-FORTUNE-SUN-1L',      DATE '2026-10-03', DATE '2026-10-05', DATE '2026-10-10', 48, 139.00, false),
  ('Colva Agencies',            'GOA-PARLEG-800G',         DATE '2026-10-16', DATE '2026-10-18', DATE '2026-10-21', 48,  76.00, false),
  ('Colva Agencies',            'GOA-COLGATE-ST-200G',     DATE '2026-10-30', DATE '2026-11-01', DATE '2026-11-01', 48,  99.00, false),
  ('Colva Agencies',            'GOA-MAGGI-12PK',          DATE '2026-11-14', DATE '2026-11-16', DATE '2026-11-20', 48, 143.00, false),
  -- Navelim: improving: late/damaged in Aug–Sep, on time since October
  ('Navelim Supply Co.',        'GOA-COLGATE-ST-200G',     DATE '2026-08-07', DATE '2026-08-09', DATE '2026-08-13', 48, 101.00, true),
  ('Navelim Supply Co.',        'GOA-AASHIRVAAD-ATTA-5KG', DATE '2026-08-21', DATE '2026-08-23', DATE '2026-08-26', 20, 247.00, false),
  ('Navelim Supply Co.',        'GOA-AMUL-BUTTER-500G',    DATE '2026-09-04', DATE '2026-09-06', DATE '2026-09-08', 24, 251.00, true),
  ('Navelim Supply Co.',        'GOA-MAGGI-12PK',          DATE '2026-09-18', DATE '2026-09-20', DATE '2026-09-21', 48, 145.00, false),
  ('Navelim Supply Co.',        'GOA-TATA-SALT-1KG',       DATE '2026-10-04', DATE '2026-10-06', DATE '2026-10-06', 96,  23.50, false),
  ('Navelim Supply Co.',        'GOA-SURF-EW-1KG',         DATE '2026-10-17', DATE '2026-10-19', DATE '2026-10-19', 36, 119.00, false),
  ('Navelim Supply Co.',        'GOA-PARLEG-800G',         DATE '2026-10-31', DATE '2026-11-02', DATE '2026-11-01', 48,  77.00, false),
  ('Navelim Supply Co.',        'GOA-COLGATE-ST-200G',     DATE '2026-11-15', DATE '2026-11-17', DATE '2026-11-17', 48, 100.00, false),
  -- Verna: thin history (one delivery, on time)
  ('Verna Trade Links',         'GOA-MAGGI-12PK',          DATE '2026-11-05', DATE '2026-11-08', DATE '2026-11-08', 48, 147.00, false)
) AS v(supplier_name, sku, ordered, promised, actual, qty, price, quality_issue)
JOIN suppliers s   ON s.name = v.supplier_name
JOIN item_master p ON p.sku  = v.sku
WHERE NOT EXISTS (
  SELECT 1 FROM supplier_order_history h
  WHERE h.supplier_id = s.supplier_id AND h.product_id = p.product_id AND h.order_date = v.ordered
);

COMMIT;

-- Quick check after applying (read-only):
-- SELECT s.name, count(h.*) AS deliveries,
--        round(avg(CASE WHEN h.on_time THEN 1 ELSE 0 END) * 100) AS on_time_pct,
--        round(avg(CASE WHEN h.quality_issue THEN 1 ELSE 0 END) * 100) AS issue_pct,
--        round(avg(h.delay_days), 1) AS avg_delay
-- FROM suppliers s LEFT JOIN supplier_order_history h USING (supplier_id)
-- WHERE s.name IN ('Salcete FMCG Distributors','Varca Wholesale Traders','Colva Agencies','Navelim Supply Co.','Verna Trade Links')
-- GROUP BY s.name ORDER BY s.name;
-- =============================================================================
-- AURA sandbox seed: 59 products, ~60 days of sales, stock, batches, procurement
-- ALL DATA IS INVENTED. Run in YOUR OWN Supabase project, never in the shared DB.
-- Run order: 020_schema_from_erp.sql  ->  021_rhea_supplier_seed.sql  ->  this file.
--
-- What it creates (sizes mirror the shared DB's shape, not its data):
--   item_master        +51 products (Rhea's seed adds 8 -> 59 total)
--   users              4 demo staff rows (no passwords)
--   sales_order        ~4,100 orders / ~10,000 lines, 2026-10-02 .. 2026-11-30
--   inventory_batches  52 (50 stocked products, 2 of them get a 2nd batch)
--   stock_ledger       one row per batch receipt + one per sale line, running balance
--   procurement_requests 9 (5 approved, 4 pending), purchase_orders 5 (confirmed),
--   invoices 1 (processing).
-- Left EMPTY on purpose, like the shared DB: demand_forecast, forecast_features,
-- customers, payments, delivery_tracking, ai_chat_logs.
-- Stock story: 2 products out of stock, 9 low, the rest comfortably above reorder level.
-- Ledger convention used here (the real one was not visible): transaction_type
-- 'purchase' (+qty) and 'sale' (-qty); current_stock = running balance per product.
-- Safe to run once; it stops if sales_order already has rows.
-- =============================================================================

BEGIN;

DO $$ BEGIN
  IF (SELECT count(*) FROM suppliers) < 5 THEN
    RAISE EXCEPTION 'Run 021_rhea_supplier_seed.sql first (suppliers are missing).';
  END IF;
  IF EXISTS (SELECT 1 FROM sales_order) THEN
    RAISE EXCEPTION 'sales_order already has rows - this seed was already run.';
  END IF;
END $$;

-- 1. Demo users (no password hashes) -------------------------------------------
INSERT INTO users (name, role, email, password_hash) VALUES
  ('Demo Owner',   'admin'::user_role,   'owner@aura-demo.example',   NULL),
  ('Demo Admin',   'admin'::user_role,   'admin@aura-demo.example',   NULL),
  ('Demo Manager', 'manager'::user_role, 'manager@aura-demo.example', NULL),
  ('Demo Staff',   'staff'::user_role,   'staff@aura-demo.example',   NULL)
ON CONFLICT (email) DO NOTHING;

-- 2. More products (Rhea's seed already added 8) ---------------------------------
INSERT INTO item_master (sku, barcode, product_name, category, brand, unit_of_measure, selling_price, reorder_level, status)
VALUES
  ('GOA-TATA-SAMPANN-MOONG-1KG', NULL, 'Tata Sampann Moong Dal 1kg', 'Pulses', 'Tata Sampann', 'pcs', 165.00, 27, 'active'),
  ('GOA-PATANJALI-MUSTARD-1L', NULL, 'Patanjali Mustard Oil 1L', 'Edible Oil', 'Patanjali', 'pcs', 175.00, 22, 'active'),
  ('GOA-BRITANNIA-MARIE-250G', NULL, 'Britannia Marie Gold 250g', 'Snacks', 'Britannia', 'pcs', 40.00, 60, 'active'),
  ('GOA-AMUL-MILK-1L', NULL, 'Amul Taaza Milk 1L', 'Dairy', 'Amul', 'pcs', 56.00, 80, 'active'),
  ('GOA-TATA-TEA-500G', NULL, 'Tata Tea Gold 500g', 'Beverages', 'Tata', 'pcs', 295.00, 24, 'active'),
  ('GOA-DETTOL-HW-200ML', NULL, 'Dettol Handwash 200ml', 'Personal Care', 'Dettol', 'pcs', 99.00, 30, 'active'),
  ('GOA-HIMALAYA-FW-100ML', NULL, 'Himalaya Neem Face Wash 100ml', 'Personal Care', 'Himalaya', 'pcs', 150.00, 20, 'active'),
  ('GOA-AMUL-CHEESE-200G', NULL, 'Amul Cheese Slices 200g', 'Dairy', 'Amul', 'pcs', 140.00, 24, 'active'),
  ('GOA-INDIAGATE-BASMATI-1KG', NULL, 'India Gate Basmati Rice 1kg', 'Staples', 'India Gate', 'pcs', 165.00, 30, 'active'),
  ('GOA-TATA-TOOR-1KG', NULL, 'Tata Sampann Toor Dal 1kg', 'Pulses', 'Tata Sampann', 'pcs', 175.00, 25, 'active'),
  ('GOA-CHANA-DAL-1KG', NULL, 'Chana Dal 1kg', 'Pulses', 'Fortune', 'pcs', 120.00, 25, 'active'),
  ('GOA-MASOOR-DAL-1KG', NULL, 'Masoor Dal 1kg', 'Pulses', 'Fortune', 'pcs', 110.00, 25, 'active'),
  ('GOA-SUGAR-1KG', NULL, 'Sugar 1kg', 'Staples', 'Madhur', 'pcs', 48.00, 80, 'active'),
  ('GOA-POHA-500G', NULL, 'Poha 500g', 'Staples', 'Tata Sampann', 'pcs', 45.00, 30, 'active'),
  ('GOA-SUJI-1KG', NULL, 'Rava Suji 1kg', 'Staples', 'Aashirvaad', 'pcs', 55.00, 30, 'active'),
  ('GOA-BESAN-500G', NULL, 'Besan 500g', 'Staples', 'Fortune', 'pcs', 70.00, 25, 'active'),
  ('GOA-MAIDA-1KG', NULL, 'Maida 1kg', 'Staples', 'Aashirvaad', 'pcs', 52.00, 25, 'active'),
  ('GOA-SAFFOLA-GOLD-1L', NULL, 'Saffola Gold Oil 1L', 'Edible Oil', 'Saffola', 'pcs', 195.00, 30, 'active'),
  ('GOA-MDH-GARAM-100G', NULL, 'MDH Garam Masala 100g', 'Spices', 'MDH', 'pcs', 85.00, 30, 'active'),
  ('GOA-EVEREST-TURMERIC-100G', NULL, 'Everest Turmeric 100g', 'Spices', 'Everest', 'pcs', 40.00, 40, 'active'),
  ('GOA-EVEREST-CHILLI-100G', NULL, 'Everest Red Chilli 100g', 'Spices', 'Everest', 'pcs', 60.00, 40, 'active'),
  ('GOA-CUMIN-100G', NULL, 'Cumin Seeds 100g', 'Spices', 'Tata Sampann', 'pcs', 55.00, 30, 'active'),
  ('GOA-AMUL-CURD-400G', NULL, 'Amul Masti Curd 400g', 'Dairy', 'Amul', 'pcs', 40.00, 50, 'active'),
  ('GOA-PANEER-200G', NULL, 'Mother Dairy Paneer 200g', 'Dairy', 'Mother Dairy', 'pcs', 90.00, 24, 'active'),
  ('GOA-AMUL-GHEE-500ML', NULL, 'Amul Ghee 500ml', 'Dairy', 'Amul', 'pcs', 330.00, 20, 'active'),
  ('GOA-REDLABEL-250G', NULL, 'Brooke Bond Red Label Tea 250g', 'Beverages', 'Brooke Bond', 'pcs', 130.00, 30, 'active'),
  ('GOA-NESCAFE-50G', NULL, 'Nescafe Classic 50g', 'Beverages', 'Nescafe', 'pcs', 175.00, 24, 'active'),
  ('GOA-BOURNVITA-500G', NULL, 'Bournvita 500g', 'Beverages', 'Cadbury', 'pcs', 255.00, 20, 'active'),
  ('GOA-COKE-2L', NULL, 'Coca-Cola 2L', 'Beverages', 'Coca-Cola', 'pcs', 95.00, 48, 'active'),
  ('GOA-REAL-MANGO-1L', NULL, 'Real Mango Juice 1L', 'Beverages', 'Real', 'pcs', 110.00, 30, 'active'),
  ('GOA-BISLERI-1L', NULL, 'Bisleri Water 1L', 'Beverages', 'Bisleri', 'pcs', 20.00, 120, 'active'),
  ('GOA-KISSAN-KETCHUP-500G', NULL, 'Kissan Tomato Ketchup 500g', 'Packaged Food', 'Kissan', 'pcs', 120.00, 28, 'active'),
  ('GOA-YIPPEE-4PK', NULL, 'Yippee Noodles 4-pack', 'Packaged Food', 'Sunfeast', 'pack', 60.00, 40, 'active'),
  ('GOA-CORNFLAKES-475G', NULL, 'Kellogg''s Corn Flakes 475g', 'Packaged Food', 'Kellogg''s', 'pcs', 210.00, 20, 'active'),
  ('GOA-HALDIRAM-BHUJIA-400G', NULL, 'Haldiram Aloo Bhujia 400g', 'Snacks', 'Haldiram''s', 'pcs', 105.00, 36, 'active'),
  ('GOA-LAYS-CLASSIC-52G', NULL, 'Lay''s Classic Salted 52g', 'Snacks', 'Lay''s', 'pcs', 20.00, 100, 'active'),
  ('GOA-KURKURE-90G', NULL, 'Kurkure Masala Munch 90g', 'Snacks', 'Kurkure', 'pcs', 20.00, 100, 'active'),
  ('GOA-OREO-120G', NULL, 'Oreo Biscuits 120g', 'Snacks', 'Cadbury', 'pcs', 40.00, 60, 'active'),
  ('GOA-GOODDAY-200G', NULL, 'Britannia Good Day Butter 200g', 'Snacks', 'Britannia', 'pcs', 35.00, 60, 'active'),
  ('GOA-DARKFANTASY-75G', NULL, 'Sunfeast Dark Fantasy 75g', 'Snacks', 'Sunfeast', 'pcs', 40.00, 40, 'active'),
  ('GOA-VIM-LIQUID-500ML', NULL, 'Vim Dishwash Liquid 500ml', 'Home Care', 'Vim', 'pcs', 110.00, 30, 'active'),
  ('GOA-HARPIC-500ML', NULL, 'Harpic Toilet Cleaner 500ml', 'Home Care', 'Harpic', 'pcs', 105.00, 30, 'active'),
  ('GOA-LIZOL-975ML', NULL, 'Lizol Floor Cleaner 975ml', 'Home Care', 'Lizol', 'pcs', 215.00, 20, 'active'),
  ('GOA-COMFORT-860ML', NULL, 'Comfort Fabric Conditioner 860ml', 'Home Care', 'Comfort', 'pcs', 230.00, 18, 'active'),
  ('GOA-ARIEL-MATIC-1KG', NULL, 'Ariel Matic Detergent 1kg', 'Home Care', 'Ariel', 'pcs', 280.00, 20, 'active'),
  ('GOA-COLIN-500ML', NULL, 'Colin Glass Cleaner 500ml', 'Home Care', 'Colin', 'pcs', 100.00, 20, 'active'),
  ('GOA-DOVE-SOAP-3PK', NULL, 'Dove Soap 3x100g', 'Personal Care', 'Dove', 'pack', 175.00, 30, 'active'),
  ('GOA-LIFEBUOY-125G', NULL, 'Lifebuoy Soap 125g', 'Personal Care', 'Lifebuoy', 'pcs', 35.00, 60, 'active'),
  ('GOA-CLINIC-PLUS-340ML', NULL, 'Clinic Plus Shampoo 340ml', 'Personal Care', 'Clinic Plus', 'pcs', 195.00, 24, 'active'),
  ('GOA-DABUR-RED-200G', NULL, 'Dabur Red Toothpaste 200g', 'Personal Care', 'Dabur', 'pcs', 130.00, 40, 'active'),
  ('GOA-PARACHUTE-500ML', NULL, 'Parachute Coconut Oil 500ml', 'Personal Care', 'Parachute', 'pcs', 220.00, 28, 'active')
ON CONFLICT (sku) DO NOTHING;

-- 3. Which products are stocked and sold: the first 50 by product_id -------------
CREATE TEMP TABLE stocked AS
SELECT product_id, sku, selling_price, reorder_level,
       row_number() OVER (ORDER BY product_id) AS rn
FROM item_master WHERE status = 'active';
DELETE FROM stocked WHERE rn > 50;

CREATE TEMP TABLE pick AS
SELECT array_agg(product_id ORDER BY product_id) AS ids, count(*)::int AS n FROM stocked;

-- 4. Sales: 60 days, ~68 orders a day, 1-4 lines per order, popular items sell more
INSERT INTO sales_order (order_id, product_id, qty_sold, unit_price, tot_amt, sale_date, store_location)
WITH days AS (
  SELECT d::date AS day FROM generate_series('2026-10-02'::date, '2026-11-30'::date, interval '1 day') d
), orders AS (
  SELECT row_number() OVER (ORDER BY day, k)::int AS order_id, day
  FROM days CROSS JOIN LATERAL generate_series(1, 55 + (extract(doy FROM day)::int % 27)) k
), lines AS (
  SELECT o.order_id, o.day, l AS line
  FROM orders o CROSS JOIN LATERAL generate_series(1, 1 + (o.order_id % 4)) l
), chosen AS (
  SELECT ln.order_id, ln.day, ln.line,
         p.ids[1 + floor(p.n * power((abs(hashtext(ln.order_id || '-' || ln.line || 'p')) % 100000) / 100000.0, 1.8))::int] AS product_id,
         1 + ((abs(hashtext(ln.order_id || '-' || ln.line || 'q')) % 4) = 0)::int AS qty
  FROM lines ln CROSS JOIN pick p
)
SELECT c.order_id, c.product_id, c.qty, i.selling_price, c.qty * i.selling_price,
       c.day + make_interval(hours => 8 + abs(hashtext(c.order_id::text || 'h')) % 13,
                             mins  => abs(hashtext(c.order_id::text || 'm')) % 60),
       'Varca'
FROM chosen c JOIN item_master i USING (product_id)
ORDER BY c.order_id, c.line;

-- 5. Where each product should END UP on 30 Nov ------------------------------------
CREATE TEMP TABLE tgt AS
SELECT s.product_id, s.sku, s.reorder_level, s.selling_price,
       coalesce(sd.sold, 0) AS sold,
       CASE
         WHEN s.sku IN ('GOA-AMUL-BUTTER-500G', 'GOA-TATA-SAMPANN-MOONG-1KG') THEN 0
         WHEN s.sku IN ('GOA-PATANJALI-MUSTARD-1L', 'GOA-PARLEG-800G', 'GOA-MAGGI-12PK', 'GOA-BRITANNIA-MARIE-250G', 'GOA-AMUL-MILK-1L', 'GOA-TATA-TEA-500G', 'GOA-DETTOL-HW-200ML', 'GOA-HIMALAYA-FW-100ML', 'GOA-AMUL-CHEESE-200G') THEN greatest(1, round(s.reorder_level * (0.3 + (abs(hashtext(s.sku)) % 6) / 10.0)))
         ELSE round(s.reorder_level * (1.5 + (abs(hashtext(s.sku)) % 250) / 100.0))
       END::int AS end_stock
FROM stocked s
LEFT JOIN (SELECT product_id, sum(qty_sold)::int AS sold FROM sales_order GROUP BY product_id) sd USING (product_id);

-- 6. Batches: one opening batch each, received 1 Oct, big enough to cover all sales
INSERT INTO inventory_batches (product_id, batch_number, expiry_date, manufacturing_date, supplier_id,
                               quantity_received, quantity_available, unit_cost, received_date, status)
SELECT t.product_id, 'B' || lpad(t.product_id::text, 3, '0') || '-01',
       date '2026-10-01' + 150 + (abs(hashtext(t.sku)) % 150), date '2026-09-15',
       (SELECT supplier_id FROM suppliers ORDER BY supplier_id OFFSET (abs(hashtext(t.sku)) % 4) LIMIT 1),
       t.sold + t.end_stock, t.end_stock,
       round(t.selling_price * (0.70 + (abs(hashtext(t.sku || 'c')) % 15) / 100.0), 2),
       date '2026-10-01', 'active'
FROM tgt t ORDER BY t.product_id;

-- two products get a top-up delivery on 10 Nov (so there are 52 batches)
INSERT INTO inventory_batches (product_id, batch_number, expiry_date, manufacturing_date, supplier_id,
                               quantity_received, quantity_available, unit_cost, received_date, status)
SELECT t.product_id, 'B' || lpad(t.product_id::text, 3, '0') || '-02', date '2027-05-10', date '2026-10-25',
       (SELECT supplier_id FROM suppliers ORDER BY supplier_id LIMIT 1),
       40, 40, round(t.selling_price * 0.78, 2), date '2026-11-10', 'active'
FROM tgt t WHERE t.sku IN ('GOA-AASHIRVAAD-ATTA-5KG', 'GOA-TATA-SALT-1KG');

-- 7. Stock ledger: receipts (+) and sales (-), with a running balance per product
INSERT INTO stock_ledger (product_id, transaction_type, qty, current_stock, batch_number, transaction_date, reference_id, remarks)
SELECT product_id, ttype, qty,
       sum(qty) OVER (PARTITION BY product_id ORDER BY tdate, ord, ref ROWS UNBOUNDED PRECEDING)::int,
       batch_number, tdate, ref, remarks
FROM (
  SELECT product_id, 'purchase' AS ttype, quantity_received AS qty, batch_number,
         received_date::timestamp AS tdate, 0 AS ord, batch_id AS ref, 'Batch received' AS remarks
  FROM inventory_batches
  UNION ALL
  SELECT product_id, 'sale', -qty_sold, NULL, sale_date, 1, sale_id, 'POS sale'
  FROM sales_order
) x
ORDER BY tdate, ord, ref;

-- 8. Procurement: the 9 products furthest below reorder level get a request --------
CREATE TEMP TABLE reqpick AS
SELECT t.product_id, t.reorder_level, t.selling_price, i.product_name, i.category, i.brand, i.unit_of_measure,
       row_number() OVER (ORDER BY t.end_stock::numeric / t.reorder_level, t.product_id) AS rn,
       coalesce((SELECT sp.supplier_id FROM supplier_products sp WHERE sp.product_id = t.product_id
                 ORDER BY sp.quoted_price LIMIT 1),
                (SELECT supplier_id FROM suppliers ORDER BY supplier_id LIMIT 1)) AS supplier_id
FROM tgt t JOIN item_master i USING (product_id);
DELETE FROM reqpick WHERE rn > 9;

INSERT INTO procurement_requests (request_number, title, description, status, total_estimate, required_date,
    created_at, updated_at, product_name, quantity, priority, location, reason, approved_at,
    product_id, supplier_id, request_type, category, brand, unit_of_measure)
SELECT 'PR-2026-' || lpad(rn::text, 4, '0'), 'Reorder ' || product_name, 'Stock at or below reorder level',
       CASE WHEN rn <= 5 THEN 'approved' ELSE 'pending' END,
       round(reorder_level * 2 * selling_price * 0.78, 2), date '2026-12-08' + rn::int,
       timestamptz '2026-11-12 10:00+05:30' + rn * interval '2 days',
       timestamptz '2026-11-12 10:00+05:30' + rn * interval '2 days',
       product_name, reorder_level * 2,
       CASE WHEN rn <= 2 THEN 'urgent' WHEN rn <= 6 THEN 'high' ELSE 'medium' END,
       'Varca', 'Low stock', 
       CASE WHEN rn <= 5 THEN timestamptz '2026-11-13 09:00+05:30' + rn * interval '2 days' END,
       product_id, supplier_id, 'reorder', category, brand, unit_of_measure
FROM reqpick ORDER BY rn;

INSERT INTO purchase_orders (po_number, procurement_request_id, supplier_id, status, total_amount, order_date,
    expected_delivery, approved_at, created_at, updated_at, vendor_confirmed_at, vendor_confirmation_status)
SELECT 'PO-2026-' || lpad(right(pr.request_number, 4), 4, '0'), pr.id, pr.supplier_id, 'confirmed', pr.total_estimate,
       (pr.approved_at + interval '1 day')::date, (pr.approved_at + interval '6 days')::date,
       pr.approved_at, pr.approved_at + interval '1 day', pr.approved_at + interval '1 day',
       pr.approved_at + interval '2 days', 'confirmed'
FROM procurement_requests pr WHERE pr.status = 'approved' ORDER BY pr.request_number;

-- 9. One supplier invoice, still processing -----------------------------------------
INSERT INTO invoices (supplier_id, invoice_number, invoice_date, ocr_status, total_amount, uploaded_at,
    validated_by, validated_at, purchase_order_id, po_number_on_bill, due_date, payment_mode,
    subtotal, discount_total, tax_total, grand_total, totals_verified, match_status, matched_at, payment_status)
SELECT po.supplier_id, 'INV-8841', date '2026-12-01', 'validated'::ocr_status, 7434.00, timestamp '2026-12-01 11:00',
       (SELECT user_id FROM users WHERE role = 'manager' ORDER BY user_id LIMIT 1), timestamp '2026-12-01 15:00',
       po.id, po.po_number, date '2026-12-31', 'bank_transfer',
       6300.00, 0, 1134.00, 7434.00, true, 'matched', timestamptz '2026-12-01 15:00+05:30', 'processing'
FROM purchase_orders po ORDER BY po.po_number LIMIT 1;

COMMIT;