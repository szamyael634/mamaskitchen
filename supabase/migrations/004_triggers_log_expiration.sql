-- 004_triggers_log_expiration.sql
BEGIN;

CREATE OR REPLACE FUNCTION public.log_expiration_change()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (TG_OP = 'INSERT' OR (TG_OP = 'UPDATE' AND NEW.expiration_date IS DISTINCT FROM OLD.expiration_date)) THEN
    INSERT INTO public.expiration_logs (product_id, expired_at, action, metadata)
      VALUES (COALESCE(NEW.id, OLD.id), COALESCE(NEW.expiration_date, OLD.expiration_date), 'expiration_set', jsonb_build_object('op', TG_OP));
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_log_expiration ON public.products;
CREATE TRIGGER trg_log_expiration
AFTER INSERT OR UPDATE ON public.products
FOR EACH ROW EXECUTE FUNCTION public.log_expiration_change();

COMMIT;
