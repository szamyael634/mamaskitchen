-- 001_add_product_fields.sql
BEGIN;

-- Add expiration and discount fields to products
ALTER TABLE IF EXISTS public.products
  ADD COLUMN IF NOT EXISTS expiration_date timestamptz,
  ADD COLUMN IF NOT EXISTS discount_pct int DEFAULT 0,
  ADD COLUMN IF NOT EXISTS discount_price numeric,
  ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;

COMMIT;
