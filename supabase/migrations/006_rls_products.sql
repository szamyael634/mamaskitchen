-- 006_rls_products.sql
BEGIN;

-- Enable Row Level Security on products and create conservative policies
ALTER TABLE IF EXISTS public.products ENABLE ROW LEVEL SECURITY;

-- Public read policy: allow select only for active products
CREATE POLICY IF NOT EXISTS "Public read active" ON public.products
  FOR SELECT
  USING (is_active = true);

-- Seller can insert product when they own it (owner_id column expected)
CREATE POLICY IF NOT EXISTS "Insert product by seller" ON public.products
  FOR INSERT
  WITH CHECK (auth.role() = 'authenticated' AND auth.uid() = owner_id);

-- Seller can update own products
CREATE POLICY IF NOT EXISTS "Update own product" ON public.products
  FOR UPDATE
  USING (auth.role() = 'authenticated' AND auth.uid() = owner_id)
  WITH CHECK (auth.role() = 'authenticated' AND auth.uid() = owner_id);

-- Admin full access
CREATE POLICY IF NOT EXISTS "Admin full access" ON public.products
  FOR ALL
  USING (auth.role() = 'admin')
  WITH CHECK (auth.role() = 'admin');

COMMIT;
