-- ==============================================================================
-- Migration: 20261011000002_shop_rating_tamper_protection.sql
-- Description: Hardens public.shops against unauthorized rating and metadata tampering
--              by authenticated shop owners.
--
-- Security Controls:
-- 1. Revokes broad table-level INSERT, UPDATE, DELETE on public.shops from authenticated.
-- 2. Grants column-level UPDATE privilege ONLY on legitimate storefront profile fields
--    (name, address, updated_at). Rating, owner_id, interaction_model, and id remain
--    strictly immutable to client-initiated updates.
-- 3. Replaces broad FOR ALL policy with an explicit FOR UPDATE policy restricted to
--    authenticated shop owners (USING and WITH CHECK).
-- ==============================================================================

-- 1. Revoke broad table mutations on public.shops from authenticated users
REVOKE INSERT, UPDATE, DELETE ON TABLE public.shops FROM authenticated;

-- 2. Grant column-level UPDATE strictly on legitimate storefront profile fields
GRANT UPDATE (name, address, updated_at) ON TABLE public.shops TO authenticated;

-- 3. Replace broad FOR ALL policy with hardened FOR UPDATE policy
DROP POLICY IF EXISTS "Shop owners manage own shop" ON public.shops;

CREATE POLICY "Shop owners update own shop"
    ON public.shops FOR UPDATE
    TO authenticated
    USING (owner_id IS NOT NULL AND owner_id = (SELECT auth.uid()))
    WITH CHECK (owner_id IS NOT NULL AND owner_id = (SELECT auth.uid()));
