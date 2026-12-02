-- ==============================================================================
-- GlamQ Database Migration: Customer Account Persistence
-- Migration: 20261019000000_customer_account_persistence.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Saved Shops (public.customer_saved_shops):
--    - Persists favorite shops linked to authenticated auth.users(id) and public.shops(id).
--    - Enforces unique constraint uq_customer_saved_shop (customer_id, shop_id).
--    - Strict RLS default-deny: authenticated users can only SELECT, INSERT, and DELETE their own favorites.
-- 2. Customer Addresses (public.customer_addresses):
--    - Persists customer addresses with semantic types ('home', 'work', 'other').
--    - Enforces AT MOST ONE default address per customer at database level via partial unique index.
--    - Trigger trg_customer_default_address automatically unsets prior default on same customer before insert/update.
--    - Atomic RPC set_customer_default_address(p_address_id) validates caller ownership and updates defaults safely.
--    - Strict RLS default-deny: users can only manage rows where auth.uid() = customer_id.
-- 3. Customer Notification Preferences (public.customer_notification_preferences):
--    - Persists customer alert preferences distinguishing transactional vs promotional updates.
--    - Primary key customer_id REFERENCES auth.users(id).
--    - Strict RLS default-deny: users can only manage rows where auth.uid() = customer_id.
-- 4. Minimum Privileges:
--    - ALL permissions revoked from anon and public.
--    - Only authenticated users granted SELECT, INSERT, UPDATE, DELETE on their own data.
-- ==============================================================================

-- ==============================================================================
-- 1. SAVED SHOPS TABLE (public.customer_saved_shops)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.customer_saved_shops (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    customer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_customer_saved_shop UNIQUE(customer_id, shop_id)
);

CREATE INDEX IF NOT EXISTS idx_customer_saved_shops_customer_id ON public.customer_saved_shops(customer_id);
CREATE INDEX IF NOT EXISTS idx_customer_saved_shops_shop_id ON public.customer_saved_shops(shop_id);

ALTER TABLE public.customer_saved_shops ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Customers can view their own saved shops"
    ON public.customer_saved_shops FOR SELECT
    TO authenticated
    USING (auth.uid() = customer_id);

CREATE POLICY "Customers can add saved shops"
    ON public.customer_saved_shops FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Customers can delete their own saved shops"
    ON public.customer_saved_shops FOR DELETE
    TO authenticated
    USING (auth.uid() = customer_id);

-- ==============================================================================
-- 2. CUSTOMER ADDRESSES TABLE (public.customer_addresses)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.customer_addresses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    customer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    label TEXT NOT NULL CHECK (length(trim(label)) > 0),
    address_type TEXT NOT NULL DEFAULT 'home' CHECK (address_type IN ('home', 'work', 'other')),
    recipient_name TEXT NOT NULL CHECK (length(trim(recipient_name)) > 0),
    recipient_phone TEXT NOT NULL CHECK (length(trim(recipient_phone)) >= 7),
    address_line1 TEXT NOT NULL CHECK (length(trim(address_line1)) > 0),
    address_line2 TEXT,
    city TEXT NOT NULL CHECK (length(trim(city)) > 0),
    state TEXT NOT NULL CHECK (length(trim(state)) > 0),
    postal_code TEXT NOT NULL CHECK (length(trim(postal_code)) >= 4),
    landmark TEXT,
    delivery_instructions TEXT,
    is_default BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- At most one default address per customer enforced at database engine level
CREATE UNIQUE INDEX IF NOT EXISTS uq_customer_addresses_single_default
    ON public.customer_addresses (customer_id)
    WHERE (is_default = true);

CREATE INDEX IF NOT EXISTS idx_customer_addresses_customer_id
    ON public.customer_addresses(customer_id);

-- Trigger function to atomically unset previous default before marking a new default
CREATE OR REPLACE FUNCTION public.handle_customer_default_address()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.is_default = true THEN
        IF TG_OP = 'INSERT' OR OLD.is_default IS DISTINCT FROM true THEN
            UPDATE public.customer_addresses
            SET is_default = false, updated_at = now()
            WHERE customer_id = NEW.customer_id
              AND id IS DISTINCT FROM NEW.id
              AND is_default = true;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

DROP TRIGGER IF EXISTS trg_customer_default_address ON public.customer_addresses;
CREATE TRIGGER trg_customer_default_address
    BEFORE INSERT OR UPDATE OF is_default ON public.customer_addresses
    FOR EACH ROW
    WHEN (NEW.is_default = true)
    EXECUTE FUNCTION public.handle_customer_default_address();

ALTER TABLE public.customer_addresses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Customers can view their own addresses"
    ON public.customer_addresses FOR SELECT
    TO authenticated
    USING (auth.uid() = customer_id);

CREATE POLICY "Customers can insert their own addresses"
    ON public.customer_addresses FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Customers can update their own addresses"
    ON public.customer_addresses FOR UPDATE
    TO authenticated
    USING (auth.uid() = customer_id)
    WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Customers can delete their own addresses"
    ON public.customer_addresses FOR DELETE
    TO authenticated
    USING (auth.uid() = customer_id);

-- Atomic RPC function to set default address safely
CREATE OR REPLACE FUNCTION public.set_customer_default_address(p_address_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_addr_exists BOOLEAN;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    -- Verify caller owns the address
    SELECT EXISTS (
        SELECT 1 FROM public.customer_addresses
        WHERE id = p_address_id AND customer_id = v_caller_id
    ) INTO v_addr_exists;

    IF NOT v_addr_exists THEN
        RAISE EXCEPTION 'Address not found or unauthorized' USING ERRCODE = 'P0002';
    END IF;

    -- Clear previous default
    UPDATE public.customer_addresses
    SET is_default = false, updated_at = now()
    WHERE customer_id = v_caller_id AND is_default = true AND id <> p_address_id;

    -- Set new default
    UPDATE public.customer_addresses
    SET is_default = true, updated_at = now()
    WHERE id = p_address_id AND customer_id = v_caller_id;

    RETURN jsonb_build_object('success', true, 'address_id', p_address_id);
END;
$$;

-- ==============================================================================
-- 3. CUSTOMER NOTIFICATION PREFERENCES TABLE (public.customer_notification_preferences)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.customer_notification_preferences (
    customer_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    booking_confirmations BOOLEAN NOT NULL DEFAULT true,
    appointment_reminders BOOLEAN NOT NULL DEFAULT true,
    turn_approaching_alerts BOOLEAN NOT NULL DEFAULT true,
    promotional_updates BOOLEAN NOT NULL DEFAULT false,
    email_receipts BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.customer_notification_preferences ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Customers can view their own notification preferences"
    ON public.customer_notification_preferences FOR SELECT
    TO authenticated
    USING (auth.uid() = customer_id);

CREATE POLICY "Customers can insert their own notification preferences"
    ON public.customer_notification_preferences FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Customers can update their own notification preferences"
    ON public.customer_notification_preferences FOR UPDATE
    TO authenticated
    USING (auth.uid() = customer_id)
    WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Customers can delete their own notification preferences"
    ON public.customer_notification_preferences FOR DELETE
    TO authenticated
    USING (auth.uid() = customer_id);

-- ==============================================================================
-- 4. MINIMUM PRIVILEGE GRANTS & RESTRICTIONS
-- ==============================================================================
REVOKE ALL ON public.customer_saved_shops FROM anon, public;
REVOKE ALL ON public.customer_addresses FROM anon, public;
REVOKE ALL ON public.customer_notification_preferences FROM anon, public;
REVOKE ALL ON FUNCTION public.set_customer_default_address(UUID) FROM anon, public;

GRANT SELECT, INSERT, DELETE ON public.customer_saved_shops TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_addresses TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_notification_preferences TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_customer_default_address(UUID) TO authenticated;
