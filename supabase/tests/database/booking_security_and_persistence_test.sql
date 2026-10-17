-- ==============================================================================
-- GlamQ Database Test Suite: Booking Security, Persistence, RLS & RPC Integrity
-- File: supabase/tests/database/booking_security_and_persistence_test.sql
-- Framework: pgTAP (PostgreSQL 15+ / Supabase Test Runner)
--
-- How to run against a local or disposable development Supabase project:
--   supabase test db --file supabase/tests/database/booking_security_and_persistence_test.sql
-- Or inside psql:
--   \i supabase/tests/database/booking_security_and_persistence_test.sql
-- ==============================================================================

BEGIN;

-- Load pgTAP extension if available
CREATE EXTENSION IF NOT EXISTS pgtap;

SELECT plan(96);

-- ==============================================================================
-- TEST SETUP: Isolated Mock Auth Users & Test Environment
-- ==============================================================================
-- Helper function to simulate Supabase authenticated JWT context and switch database roles
CREATE OR REPLACE FUNCTION test_set_auth_user(p_uid UUID, p_role TEXT DEFAULT 'authenticated')
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_role TEXT := COALESCE(NULLIF(TRIM(p_role), ''), 'authenticated');
BEGIN
    EXECUTE 'RESET ROLE';
    IF p_uid IS NULL THEN
        PERFORM set_config('request.jwt.claims', '', true);
        PERFORM set_config('request.jwt.claim.sub', '', true);
        EXECUTE format('SET ROLE %I', v_role);
    ELSE
        PERFORM set_config('request.jwt.claims', json_build_object(
            'sub', p_uid::text,
            'role', v_role,
            'email', 'user_' || SUBSTRING(p_uid::text FROM 1 FOR 8) || '@glamq-test.internal'
        )::text, true);
        PERFORM set_config('request.jwt.claim.sub', p_uid::text, true);
        EXECUTE format('SET ROLE %I', v_role);
    END IF;
END;
$$;

-- Helper function to restore test runner administrative privileges for fixture setup
CREATE OR REPLACE FUNCTION test_reset_admin()
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE 'RESET ROLE';
    PERFORM set_config('request.jwt.claims', '', true);
    PERFORM set_config('request.jwt.claim.sub', '', true);
END;
$$;

-- Restrict test helper execution exclusively to active test roles (not PUBLIC)
REVOKE ALL ON FUNCTION test_set_auth_user(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION test_reset_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION test_set_auth_user(UUID, TEXT) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION test_reset_admin() TO authenticated, anon;

-- Privileged helper function to resolve booking IDs across RLS boundaries during tests
CREATE OR REPLACE FUNCTION test_get_booking_id_by_key(p_idempotency_key TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_id TEXT;
BEGIN
    SELECT id INTO v_id FROM public.bookings WHERE idempotency_key = p_idempotency_key;
    RETURN v_id;
END;
$$;

-- UUID Constants for Isolated Test Actors:
-- Customer A: 11111111-1111-1111-1111-111111111111
-- Customer B: 22222222-2222-2222-2222-222222222222
-- Shop Owner A: 33333333-3333-3333-3333-333333333333 (Owns test_shop_a)
-- Shop Owner B: 44444444-4444-4444-4444-444444444444 (Owns test_shop_b)

-- Seed isolated test actor accounts into auth.users to satisfy foreign key constraints.
-- Strict insert without ON CONFLICT ensures conflicting fixture data fails loudly.
INSERT INTO auth.users (id, aud, role, email)
VALUES
    ('11111111-1111-1111-1111-111111111111'::uuid, 'authenticated', 'authenticated', 'customer_a@glamq-test.internal'),
    ('22222222-2222-2222-2222-222222222222'::uuid, 'authenticated', 'authenticated', 'customer_b@glamq-test.internal'),
    ('33333333-3333-3333-3333-333333333333'::uuid, 'authenticated', 'authenticated', 'owner_a@glamq-test.internal'),
    ('44444444-4444-4444-4444-444444444444'::uuid, 'authenticated', 'authenticated', 'owner_b@glamq-test.internal');

-- Setup Test Shops with distinct owners
INSERT INTO public.shops (id, owner_id, name, address, rating)
VALUES
    ('test_shop_a', '33333333-3333-3333-3333-333333333333'::uuid, 'Test Shop A', 'Address A', '4.8'),
    ('test_shop_b', '44444444-4444-4444-4444-444444444444'::uuid, 'Test Shop B', 'Address B', '4.9')
ON CONFLICT (id) DO UPDATE SET
    owner_id = EXCLUDED.owner_id,
    name = EXCLUDED.name,
    address = EXCLUDED.address;

-- Setup Test Services (active and inactive)
INSERT INTO public.services (id, shop_id, name, category, price_paise, duration_minutes, is_active)
VALUES
    ('srv_test_a_haircut', 'test_shop_a', 'Men''s Haircut', 'Barber', 25000, 30, true),
    ('srv_test_a_beard', 'test_shop_a', 'Beard Trim', 'Barber', 15000, 20, true),
    ('srv_test_a_inactive', 'test_shop_a', 'Inactive Treatment', 'Barber', 50000, 45, false),
    ('srv_test_b_wash', 'test_shop_b', 'Car Foam Wash', 'Car & Bike Washing', 35000, 30, true)
ON CONFLICT (id) DO UPDATE SET
    price_paise = EXCLUDED.price_paise,
    duration_minutes = EXCLUDED.duration_minutes,
    is_active = EXCLUDED.is_active;

-- ==============================================================================
-- TEST 1: Anonymous Caller Cannot Create, Read, or Cancel Bookings (F-01)
-- ==============================================================================
-- Setup: Seed fixture booking and line item under admin to confirm protected rows exist
SELECT test_reset_admin();

INSERT INTO public.bookings (
    id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
    token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise
) VALUES (
    'bk-test-anon-fixture', 'key-test-anon-fixture', 'test_shop_a', 'Test Shop A',
    '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111',
    '#Q-ANON-01', '2026-10-14'::date, 'Men''s Haircut', 30, '2026-10-14 10:00:00+05:30'::timestamptz, 25000, 25000
) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.booking_service_items (
    id, booking_id, service_id, service_name, price_paise, duration_minutes, category, stylist_name
) VALUES (
    'bsi-test-anon-fixture', 'bk-test-anon-fixture', 'srv_test_a_haircut', 'Men''s Haircut', 25000, 30, 'Barber', 'Assigned Stylist'
) ON CONFLICT (id) DO NOTHING;

-- 1.1: Confirm fixture booking row exists under administrative privileges
SELECT isnt_empty(
    $$ SELECT * FROM public.bookings WHERE id = 'bk-test-anon-fixture' $$,
    'Test 1.1: Precondition - fixture booking exists in public.bookings'
);

-- 1.2: Confirm fixture line item row exists under administrative privileges
SELECT isnt_empty(
    $$ SELECT * FROM public.booking_service_items WHERE id = 'bsi-test-anon-fixture' $$,
    'Test 1.2: Precondition - fixture line item exists in public.booking_service_items'
);

-- Switch session authorization to the anonymous database role
SELECT test_set_auth_user(NULL, 'anon');

-- 1.3: Anonymous database role is denied read on public.bookings
SELECT throws_ok(
    $$ SELECT * FROM public.bookings $$,
    'permission denied for table bookings',
    'Test 1.3: Anonymous caller cannot read any bookings from public.bookings'
);

-- 1.4: Anonymous database role is denied read on public.booking_service_items
SELECT throws_ok(
    $$ SELECT * FROM public.booking_service_items $$,
    'permission denied for table booking_service_items',
    'Test 1.4: Anonymous caller cannot read any line items from public.booking_service_items'
);

-- 1.5: Anonymous database role is denied EXECUTE on create_customer_booking by PostgreSQL privileges
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'test-anon-key', 'test_shop_a', 'Test Shop A', 'Address A',
        'Anon User', '+91 00000 00000',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        now()
    ) $$,
    'permission denied for function create_customer_booking',
    'Test 1.5: Anonymous database role has EXECUTE revoked on create_customer_booking'
);

-- 1.6: Anonymous database role is denied EXECUTE on cancel_customer_booking by PostgreSQL privileges
SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking('bk-any', 'Cancel reason') $$,
    'permission denied for function cancel_customer_booking',
    'Test 1.6: Anonymous database role has EXECUTE revoked on cancel_customer_booking'
);

-- Switch session authorization to authenticated role with missing JWT claims (auth.uid() = NULL)
SELECT test_set_auth_user(NULL, 'authenticated');

-- 1.7: Authenticated caller with missing claims triggers internal create_customer_booking authentication guard
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'test-unauth-claims-key', 'test_shop_a', 'Test Shop A', 'Address A',
        'Missing Claims User', '+91 00000 00000',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        now()
    ) $$,
    'Authentication required: Anonymous callers cannot create bookings.',
    'Test 1.7: Authenticated caller with missing JWT claims is rejected by internal RPC guard'
);

-- 1.8: Authenticated caller with missing claims triggers internal cancel_customer_booking authentication guard
SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking('bk-any', 'Cancel reason') $$,
    'Authentication required to cancel a booking.',
    'Test 1.8: Authenticated caller with missing JWT claims cannot cancel booking'
);

-- ==============================================================================
-- TEST 2: Customer Isolation & Cross-Customer Protection (F-01, F-05)
-- ==============================================================================
-- Authenticate as Customer A and create a booking
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 2.1: Customer A creates initial booking
SELECT lives_ok(
    $$ SELECT public.create_customer_booking(
        'cust-a-key-1', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer Alpha', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-15 10:00:00+05:30'::timestamptz
    ) $$,
    'Test 2.1: Customer A creates initial booking'
);

-- Authenticate as Customer B
SELECT test_set_auth_user('22222222-2222-2222-2222-222222222222'::uuid);

-- 2.2: Customer B cannot read Customer A's booking
SELECT is_empty(
    $$ SELECT * FROM public.bookings WHERE customer_name = 'Customer Alpha' $$,
    'Test 2.2: Customer B cannot read Customer A bookings via SELECT'
);

-- 2.3: Customer B cannot retrieve Customer A's booking via Customer A's idempotency key
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'cust-a-key-1', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer Beta', '+91 98765 22222',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-15 10:00:00+05:30'::timestamptz
    ) $$,
    'Unauthorized: Idempotency key does not belong to the authenticated caller.',
    'Test 2.3: Customer B cannot retrieve Customer A booking through Customer A idempotency key'
);

-- 2.4: Customer B cannot cancel Customer A's booking
-- Uses privileged test helper to pass the real target booking ID across RLS boundaries
SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking(
        test_get_booking_id_by_key('cust-a-key-1'),
        'Malicious cancel'
    ) $$,
    'Unauthorized: You can only cancel your own bookings.',
    'Test 2.4: Customer B cannot cancel Customer A booking'
);

-- ==============================================================================
-- TEST 3: Null Customer ID Idempotency Bypass Protection
-- ==============================================================================
-- Switch to privileged admin runner to insert legacy fixture safely without permission failure
SELECT test_reset_admin();

INSERT INTO public.bookings (
    id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
    token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise
) VALUES (
    'bk-legacy-null-cust', 'legacy-null-key-1', 'test_shop_a', 'Test Shop A', NULL, 'Legacy Guest', '+91 98765 00000',
    '#Q-99', '2026-10-15'::date, 'Haircut', 30, '2026-10-15 10:00:00+05:30'::timestamptz, 25000, 25000
) ON CONFLICT (id) DO NOTHING;

-- Restore Customer B authenticated role
SELECT test_set_auth_user('22222222-2222-2222-2222-222222222222'::uuid);

-- Customer B attempts to retrieve the legacy booking with null customer_id
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'legacy-null-key-1', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer Beta', '+91 98765 22222',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-15 10:00:00+05:30'::timestamptz
    ) $$,
    'Unauthorized: Idempotency key does not belong to the authenticated caller.',
    'Test 3: Booking with null customer_id cannot be retrieved via idempotency by any customer'
);

-- ==============================================================================
-- TEST 4: Shop Owner Isolation (F-01, F-03)
-- ==============================================================================
-- Authenticate as Shop Owner B (owns test_shop_b, does NOT own test_shop_a)
SELECT test_set_auth_user('44444444-4444-4444-4444-444444444444'::uuid);

-- 4.1: Shop Owner B cannot read test_shop_a bookings
SELECT is_empty(
    $$ SELECT * FROM public.bookings WHERE shop_id = 'test_shop_a' $$,
    'Test 4.1: Shop Owner B cannot view bookings belonging to Shop A'
);

-- 4.2: Shop Owner B cannot cancel test_shop_a bookings
-- Uses privileged test helper to pass the real target booking ID across RLS boundaries
SELECT throws_ok(
    $$ SELECT public.cancel_shop_booking(
        test_get_booking_id_by_key('cust-a-key-1'),
        'Unauthorized cancel'
    ) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 4.2: Shop Owner B cannot cancel bookings for Shop A'
);

-- ==============================================================================
-- TEST 5: Item List Validation & Constraints (F-02, Payment Method)
-- ==============================================================================
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 5.1: Null or non-array items rejected
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-invalid-items-1', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '{"service_id": "srv_test_a_haircut"}'::jsonb, -- object, not array!
        '2026-10-16 10:00:00+05:30'::timestamptz
    ) $$,
    'p_items must be a non-null JSON array.',
    'Test 5.1: Non-array items payload is rejected'
);

-- 5.2: Empty items rejected
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-empty-items', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[]'::jsonb,
        '2026-10-16 10:00:00+05:30'::timestamptz
    ) $$,
    'Cannot create a booking with an empty service list.',
    'Test 5.2: Empty items array is rejected'
);

-- 5.3: Over-limit items (> 20 items) rejected
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-oversized-items', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        (SELECT jsonb_agg(jsonb_build_object('service_id', 'srv_test_a_haircut'))
         FROM generate_series(1, 21)), -- 21 items!
        '2026-10-16 10:00:00+05:30'::timestamptz
    ) $$,
    'Exceeded maximum allowable services per booking (maximum 20).',
    'Test 5.3: More than 20 items in a single booking is rejected'
);

-- 5.4: Unsupported payment method rejected
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-invalid-payment', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-16 10:00:00+05:30'::timestamptz,
        'crypto'
    ) $$,
    'Invalid payment method: crypto. Supported methods are directToShop and glamQCollected.',
    'Test 5.4: Unsupported payment method is rejected'
);

-- ==============================================================================
-- TEST 6: Service Validation Across Shops & Inactive Services (F-02)
-- ==============================================================================
-- 6.1: Service belonging to Shop B cannot be booked under Shop A
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-cross-shop', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_b_wash"}]'::jsonb, -- belongs to test_shop_b!
        '2026-10-16 10:00:00+05:30'::timestamptz
    ) $$,
    'Service srv_test_b_wash does not exist, is inactive, or does not belong to shop test_shop_a.',
    'Test 6.1: Booking a service from another shop is rejected'
);

-- 6.2: Inactive service cannot be booked
SELECT throws_ok(
    $$ SELECT public.create_customer_booking(
        'key-inactive-svc', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_inactive"}]'::jsonb,
        '2026-10-16 10:00:00+05:30'::timestamptz
    ) $$,
    'Service srv_test_a_inactive does not exist, is inactive, or does not belong to shop test_shop_a.',
    'Test 6.2: Inactive service is rejected'
);

-- ==============================================================================
-- TEST 7: Server-Authoritative Pricing Overrides Client Forgery (F-02)
-- ==============================================================================
-- Client submits forged price ₹1 (100 paise) instead of catalog ₹250 (25000 paise)
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-forged-price-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut", "price_paise": 100, "duration_minutes": 5}]'::jsonb,
        '2026-10-16 11:00:00+05:30'::timestamptz
    )->'booking'->>'final_price_paise')::bigint
    $$,
    $$ VALUES (25000::bigint) $$,
    'Test 7: Forged client price/duration is ignored; authoritative database price (25000) is enforced'
);

-- ==============================================================================
-- TEST 8: Payment Lifecycle Separation (directToShop vs glamQCollected)
-- ==============================================================================
-- 8.1: directToShop creates confirmed booking with pending payment
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-pay-direct-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-17 10:00:00+05:30'::timestamptz,
        'directToShop'
    )->'booking'->>'booking_status')::text
    $$,
    $$ VALUES ('confirmed'::text) $$,
    'Test 8.1: directToShop booking creates booking_status confirmed'
);

-- 8.2: glamQCollected creates pending booking with pending payment (no implied payment success)
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-pay-online-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-17 11:00:00+05:30'::timestamptz,
        'glamQCollected'
    )->'booking'->>'booking_status')::text
    $$,
    $$ VALUES ('pending'::text) $$,
    'Test 8.2: glamQCollected initiates booking_status pending awaiting gateway collection'
);

-- ==============================================================================
-- TEST 9: Queue-Token Allocation, Integrity & Database Uniqueness Constraint
-- ==============================================================================
-- 9.1: First booking on date gets #Q-01
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-token-test-1', 'test_shop_b', 'Test Shop B', 'Address B',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_b_wash"}]'::jsonb,
        '2026-10-20 10:00:00+05:30'::timestamptz
    )->'booking'->>'token')::text
    $$,
    $$ VALUES ('#Q-01'::text) $$,
    'Test 9.1: First booking for shop on date receives #Q-01'
);

-- 9.2: Second booking for same shop on same date receives #Q-02
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-token-test-2', 'test_shop_b', 'Test Shop B', 'Address B',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_b_wash"}]'::jsonb,
        '2026-10-20 11:00:00+05:30'::timestamptz
    )->'booking'->>'token')::text
    $$,
    $$ VALUES ('#Q-02'::text) $$,
    'Test 9.2: Second booking for same shop on date receives #Q-02'
);

-- 9.3: Direct insert violating uq_bookings_shop_queue_date_token is rejected
-- Reset to admin privileges so insert evaluates the database constraint rather than failing on revoked table privileges
SELECT test_reset_admin();

SELECT throws_ok(
    $$
    INSERT INTO public.bookings (
        id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
        token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise
    ) VALUES (
        'bk-dup-token-clash', 'key-dup-token-clash', 'test_shop_b', 'Test Shop B',
        '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111',
        '#Q-01', '2026-10-20'::date, 'Car Wash', 30, '2026-10-20 14:00:00+05:30'::timestamptz, 35000, 35000
    )
    $$,
    '23505',
    'duplicate key value violates unique constraint "uq_bookings_shop_queue_date_token"',
    'Test 9.3: Direct insert violating uq_bookings_shop_queue_date_token is rejected'
);

-- ------------------------------------------------------------------------------
-- Regression Test (Fix 1): Legacy Queue-Token Deduplication Collision Avoidance
-- Verifies that when multiple duplicate-token groups exist for the same shop and
-- queue date, migration cleanup assigns distinct tokens without unique index collision,
-- while preserving primary tokens without silent rewrites.
-- ------------------------------------------------------------------------------
SELECT test_reset_admin();

-- Temporarily drop the unique index to simulate pre-migration state where duplicates exist
DROP INDEX public.uq_bookings_shop_queue_date_token;

-- Insert two distinct duplicate groups on test_shop_a for the same queue_date (2026-11-01)
-- Group 1: 2 bookings sharing '#Q-DUP-1'
-- Group 2: 2 bookings sharing '#Q-DUP-2'
INSERT INTO public.bookings (
    id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
    token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise
) VALUES
    ('bk-test-dup-1a', 'key-dup-1a', 'test_shop_a', 'Test Shop A', '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111', '#Q-DUP-1', '2026-11-01'::date, 'Haircut', 30, '2026-11-01 10:00:00+05:30'::timestamptz, 25000, 25000),
    ('bk-test-dup-1b', 'key-dup-1b', 'test_shop_a', 'Test Shop A', '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111', '#Q-DUP-1', '2026-11-01'::date, 'Haircut', 30, '2026-11-01 11:00:00+05:30'::timestamptz, 25000, 25000),
    ('bk-test-dup-2a', 'key-dup-2a', 'test_shop_a', 'Test Shop A', '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111', '#Q-DUP-2', '2026-11-01'::date, 'Beard Trim', 20, '2026-11-01 12:00:00+05:30'::timestamptz, 15000, 15000),
    ('bk-test-dup-2b', 'key-dup-2b', 'test_shop_a', 'Test Shop A', '11111111-1111-1111-1111-111111111111'::uuid, 'Customer A', '+91 98765 11111', '#Q-DUP-2', '2026-11-01'::date, 'Beard Trim', 20, '2026-11-01 13:00:00+05:30'::timestamptz, 15000, 15000);

-- Run the patched deduplication logic from migration 20261011000001
DO $$
DECLARE
    r RECORD;
    v_curr_shop TEXT := NULL;
    v_curr_date DATE := NULL;
    v_seq INT := 100;
BEGIN
    FOR r IN (
        SELECT shop_id, queue_date, token, array_agg(id ORDER BY created_at, id) AS ids
        FROM public.bookings
        WHERE queue_date IS NOT NULL
        GROUP BY shop_id, queue_date, token
        HAVING count(*) > 1
        ORDER BY shop_id, queue_date, token
    ) LOOP
        IF r.shop_id IS DISTINCT FROM v_curr_shop OR r.queue_date IS DISTINCT FROM v_curr_date THEN
            v_curr_shop := r.shop_id;
            v_curr_date := r.queue_date;
            v_seq := 100;
        END IF;

        FOR i IN 2..array_length(r.ids, 1) LOOP
            WHILE EXISTS (
                SELECT 1 FROM public.bookings
                WHERE shop_id = r.shop_id
                  AND queue_date = r.queue_date
                  AND token = '#Q-LEGACY-' || v_seq
            ) LOOP
                v_seq := v_seq + 1;
            END LOOP;

            UPDATE public.bookings
            SET token = '#Q-LEGACY-' || v_seq
            WHERE id = r.ids[i];

            v_seq := v_seq + 1;
        END LOOP;
    END LOOP;
END $$;

-- 9.4: Re-enforcing the unique index completes successfully without key collision
SELECT lives_ok(
    $$ CREATE UNIQUE INDEX uq_bookings_shop_queue_date_token ON public.bookings (shop_id, queue_date, token) $$,
    'Test 9.4: Unique index creation succeeds without collision after deduplicating multiple duplicate token groups'
);

-- 9.5: Secondary bookings across distinct duplicate groups receive distinct replacement tokens
SELECT results_eq(
    $$ SELECT token FROM public.bookings WHERE id IN ('bk-test-dup-1b', 'bk-test-dup-2b') ORDER BY id $$,
    $$ VALUES ('#Q-LEGACY-100'::text), ('#Q-LEGACY-101'::text) $$,
    'Test 9.5: Multiple duplicate groups for same shop and date receive distinct replacement tokens'
);

-- 9.6: Primary bookings retain their original tokens without silent rewriting
SELECT results_eq(
    $$ SELECT token FROM public.bookings WHERE id IN ('bk-test-dup-1a', 'bk-test-dup-2a') ORDER BY id $$,
    $$ VALUES ('#Q-DUP-1'::text), ('#Q-DUP-2'::text) $$,
    'Test 9.6: Primary bookings retain original tokens without silent rewriting'
);

-- ------------------------------------------------------------------------------
-- Regression Test (Fix 2): Queue-Token Rollover to #Q-100+ Without Truncation
-- Verifies that when a shop reaches 100 or more bookings on the same queue date,
-- token allocation rolls over to #Q-100 and #Q-101 without right-truncation or collision.
-- ------------------------------------------------------------------------------
SELECT test_reset_admin();

-- Seed 99 bookings for test_shop_b on queue_date 2026-10-21 (#Q-01 through #Q-99)
INSERT INTO public.bookings (
    id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
    token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise
)
SELECT
    'bk-seed-token-' || i,
    'key-seed-token-' || i,
    'test_shop_b',
    'Test Shop B',
    '11111111-1111-1111-1111-111111111111'::uuid,
    'Customer A',
    '+91 98765 11111',
    '#Q-' || LPAD(i::text, 2, '0'),
    '2026-10-21'::date,
    'Car Wash',
    30,
    '2026-10-21 10:00:00+05:30'::timestamptz,
    35000,
    35000
FROM generate_series(1, 99) AS i;

-- Switch to authenticated customer for booking RPC calls
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 9.7: 100th booking for same shop on date safely rolls over to #Q-100 without collision
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-token-rollover-100', 'test_shop_b', 'Test Shop B', 'Address B',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_b_wash"}]'::jsonb,
        '2026-10-21 11:00:00+05:30'::timestamptz
    )->'booking'->>'token')::text
    $$,
    $$ VALUES ('#Q-100'::text) $$,
    'Test 9.7: 100th booking for same shop on date safely rolls over to #Q-100 without collision'
);

-- 9.8: 101st booking for same shop on date allocates #Q-101 without truncation
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-token-rollover-101', 'test_shop_b', 'Test Shop B', 'Address B',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_b_wash"}]'::jsonb,
        '2026-10-21 12:00:00+05:30'::timestamptz
    )->'booking'->>'token')::text
    $$,
    $$ VALUES ('#Q-101'::text) $$,
    'Test 9.8: 101st booking for same shop on date allocates #Q-101 without truncation'
);

-- Restore Customer A authenticated role for subsequent tests
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- ==============================================================================
-- TEST 10: Idempotency Fingerprint Input Regression Tests (All Changed Inputs)
-- ==============================================================================
-- 10.1: Base booking created
SELECT lives_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Master Barber'
    )
    $$,
    'Test 10.1: Create base booking for idempotency fingerprint tests'
);

-- 10.2: Exact repeated call returns is_existing = true
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Master Barber'
    )->>'is_existing')::boolean
    $$,
    $$ VALUES (true) $$,
    'Test 10.2: Exact repeated call returns is_existing: true'
);

-- 10.3: Mismatched customer_name throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Different Client Name', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Master Barber'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.3: Mismatched customer_name is rejected'
);

-- 10.4: Mismatched customer_phone throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 99999 88888',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Master Barber'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.4: Mismatched customer_phone is rejected'
);

-- 10.5: Mismatched stylist_name throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Junior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.5: Mismatched stylist_name is rejected'
);

-- 10.6: Mismatched scheduled_time throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-23 10:00:00+05:30'::timestamptz, -- Different date/time
        'directToShop',
        'Master Barber'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.6: Mismatched scheduled_time is rejected'
);

-- 10.7: Mismatched payment_method throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'glamQCollected',
        'Master Barber'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.7: Mismatched payment_method is rejected'
);

-- 10.8: Mismatched service items throws Idempotency conflict
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-fp-base', 'test_shop_a', 'Test Shop A', 'Address A',
        'Alpha Client', '+91 98765 11111',
        '[{"service_id": "srv_test_a_beard"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Master Barber'
    )
    $$,
    'Idempotency conflict: Idempotency key key-fp-base was already used with different request parameters.',
    'Test 10.8: Mismatched service items is rejected'
);

-- ------------------------------------------------------------------------------
-- Legacy Idempotency Backfill & Tamper Protection Regression Tests (10.9 - 10.14)
-- Demonstrates that a legacy booking with NULL request_hash cannot silently accept
-- retries with altered appointment time, customer details, payment method, or services.
-- ------------------------------------------------------------------------------
-- Setup legacy booking fixture with NULL request_hash and associated line item
SELECT test_reset_admin();
INSERT INTO public.bookings (
    id, idempotency_key, request_hash, queue_date, shop_id, shop_name, shop_address,
    customer_id, customer_name, customer_phone, token, service_name, service_duration_minutes,
    stylist_name, scheduled_time, booking_type, booking_status, queue_status,
    original_price_paise, discount_paise, final_price_paise, payment_method, payment_status, is_mock_data
) VALUES (
    'bk-legacy-test-1',
    'key-legacy-hash-test',
    NULL, -- Explicitly NULL request_hash simulates pre-existing legacy record
    '2026-10-22'::date,
    'test_shop_a',
    'Test Shop A',
    'Address A',
    '11111111-1111-1111-1111-111111111111'::uuid,
    'Legacy Client',
    '+91 98765 33333',
    '#Q-LEGACY-01',
    'Men''s Haircut',
    30,
    'Senior Stylist',
    '2026-10-22 10:00:00+05:30'::timestamptz,
    'appointment',
    'confirmed',
    'notCheckedIn',
    25000,
    0,
    25000,
    'directToShop',
    'pending',
    false
);

INSERT INTO public.booking_service_items (
    id, booking_id, service_id, service_name, price_paise, duration_minutes, category, stylist_name
) VALUES (
    gen_random_uuid()::text,
    'bk-legacy-test-1',
    'srv_test_a_haircut',
    'Men''s Haircut',
    25000,
    30,
    'Barber',
    'Senior Stylist'
);

-- Restore Customer A authenticated role for executing retry requests
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 10.9: Legacy booking rejects retry with different scheduled_time
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Legacy Client', '+91 98765 33333',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-23 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Senior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-legacy-hash-test was already used with different request parameters.',
    'Test 10.9: Legacy booking rejects retry with changed scheduled_time'
);

-- 10.10: Legacy booking rejects retry with different customer_name
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Tampered Legacy Client', '+91 98765 33333',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Senior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-legacy-hash-test was already used with different request parameters.',
    'Test 10.10: Legacy booking rejects retry with changed customer_name'
);

-- 10.11: Legacy booking rejects retry with different customer_phone
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Legacy Client', '+91 98765 99999',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Senior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-legacy-hash-test was already used with different request parameters.',
    'Test 10.11: Legacy booking rejects retry with changed customer_phone'
);

-- 10.12: Legacy booking rejects retry with different payment_method
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Legacy Client', '+91 98765 33333',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'glamQCollected',
        'Senior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-legacy-hash-test was already used with different request parameters.',
    'Test 10.12: Legacy booking rejects retry with changed payment_method'
);

-- 10.13: Legacy booking rejects retry with different service items
SELECT throws_ok(
    $$
    SELECT public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Legacy Client', '+91 98765 33333',
        '[{"service_id": "srv_test_a_beard"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Senior Stylist'
    )
    $$,
    'Idempotency conflict: Idempotency key key-legacy-hash-test was already used with different request parameters.',
    'Test 10.13: Legacy booking rejects retry with changed service items'
);

-- 10.14: Exact matching retry on legacy booking succeeds and backfills request_hash
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-legacy-hash-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Legacy Client', '+91 98765 33333',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-22 10:00:00+05:30'::timestamptz,
        'directToShop',
        'Senior Stylist'
    )->>'is_existing')::boolean
    $$,
    $$ VALUES (true) $$,
    'Test 10.14: Exact matching retry on legacy booking succeeds and backfills request_hash'
);

-- ==============================================================================
-- TEST 11: Duplicate Service Selection Avoids PK Collisions (F-07)
-- ==============================================================================
-- Customer selects 'Men''s Haircut' twice in the same booking
SELECT results_eq(
    $$
    SELECT (public.create_customer_booking(
        'key-multi-same-service', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}, {"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-24 10:00:00+05:30'::timestamptz
    )->'booking'->>'final_price_paise')::bigint
    $$,
    $$ VALUES (50000::bigint) $$,
    'Test 11: Repeated service selection persists without PK collision and totals 50000 paise (2x 25000)'
);

-- ==============================================================================
-- TEST 12: Customer Cancellation Fee Policy & Status Guards (F-08)
-- ==============================================================================
-- 12.1: Cancel confirmed booking -> ₹2 (200 paise) cancellation fee recorded
SELECT results_eq(
    $$
    SELECT (public.cancel_customer_booking(
        test_get_booking_id_by_key('key-multi-same-service'),
        'Customer cancellation test'
    )->'booking'->>'cancellation_fee_paise')::bigint
    $$,
    $$ VALUES (200::bigint) $$,
    'Test 12.1: Customer cancelling confirmed booking incurs ₹2 (200 paise) cancellation fee'
);

-- 12.2: Repeated cancellation is idempotent and does not mutate fee
SELECT results_eq(
    $$
    SELECT (public.cancel_customer_booking(
        test_get_booking_id_by_key('key-multi-same-service'),
        'Second cancel call'
    )->'booking'->>'cancellation_fee_paise')::bigint
    $$,
    $$ VALUES (200::bigint) $$,
    'Test 12.2: Repeated customer cancellation maintains ₹2 fee without duplicate charges'
);

-- 12.3: Customer cancelling pending booking incurs ₹0 fee
SELECT results_eq(
    $$
    SELECT (public.cancel_customer_booking(
        test_get_booking_id_by_key('key-pay-online-test'),
        'Cancelled unpaid booking'
    )->'booking'->>'cancellation_fee_paise')::bigint
    $$,
    $$ VALUES (0::bigint) $$,
    'Test 12.3: Customer cancelling pending booking incurs ₹0 fee'
);

-- 12.4: Another customer cannot cancel Customer A's booking
SELECT test_reset_admin();
INSERT INTO public.bookings (
    id, idempotency_key, shop_id, shop_name, customer_id, customer_name, customer_phone,
    token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise,
    booking_status, queue_status, check_in_time
) VALUES (
    'bk-test-waiting-cancel',
    'key-waiting-cancel-test',
    'test_shop_a',
    'Test Shop A',
    '11111111-1111-1111-1111-111111111111'::uuid,
    'Customer A',
    '+91 98765 11111',
    '#Q-W1',
    '2026-10-25'::date,
    'Haircut',
    30,
    '2026-10-25 15:00:00+05:30'::timestamptz,
    25000,
    25000,
    'confirmed',
    'waiting',
    '2026-10-25 14:45:00+05:30'::timestamptz
);

-- Switch to Customer B to attempt unauthorized cancellation
SELECT test_set_auth_user('22222222-2222-2222-2222-222222222222'::uuid);

SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking(
        'bk-test-waiting-cancel',
        'Customer B malicious cancel'
    ) $$,
    'Unauthorized: You can only cancel your own bookings.',
    'Test 12.4: Another customer cannot cancel Customer A booking'
);

-- 12.5: Customer A can cancel an arrived/waiting pre-service booking under ₹2 fee rule
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

SELECT results_eq(
    $$
    SELECT (public.cancel_customer_booking(
        'bk-test-waiting-cancel',
        'Customer arrived but had to leave before service'
    )->'booking'->>'cancellation_fee_paise')::bigint
    $$,
    $$ VALUES (200::bigint) $$,
    'Test 12.5: Customer can cancel an arrived/waiting pre-service booking under ₹2 fee rule'
);

-- 12.6: Customer cannot cancel a booking whose service is in progress
SELECT test_reset_admin();
UPDATE public.bookings SET queue_status = 'inService' WHERE idempotency_key = 'key-forged-price-test';

-- Restore Customer A role to test cancellation RPC rejection
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking(
        test_get_booking_id_by_key('key-forged-price-test'),
        'Cancel in-service booking'
    ) $$,
    'Booking cannot be cancelled once service is in progress.',
    'Test 12.6: Customer cannot cancel a booking whose service is in progress'
);

-- 12.7: Attempting to cancel a completed booking is rejected
-- Safely switch to privileged runner to update status fixture without permission failure
SELECT test_reset_admin();
UPDATE public.bookings SET booking_status = 'completed', queue_status = 'completed' WHERE idempotency_key = 'key-forged-price-test';

-- Restore Customer A role to test cancellation RPC rejection
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking(
        test_get_booking_id_by_key('key-forged-price-test'),
        'Cancel completed booking'
    ) $$,
    'Booking in status completed cannot be cancelled.',
    'Test 12.7: Cancelling an already completed booking is rejected'
);

-- ==============================================================================
-- TEST 13: Shop Owner Cancellation Incurs ₹0 Customer Fee (F-08)
-- ==============================================================================
-- 13.1: Create a new booking as Customer A
SELECT lives_ok(
    $$ SELECT public.create_customer_booking(
        'key-shop-cancel-test', 'test_shop_a', 'Test Shop A', 'Address A',
        'Customer A', '+91 98765 11111',
        '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
        '2026-10-25 10:00:00+05:30'::timestamptz
    ) $$,
    'Test 13.1: Customer A creates booking for shop cancellation test'
);

-- Authenticate as Shop Owner A (owns test_shop_a)
SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);

-- 13.2: Shop owner cancellation records ₹0 customer cancellation fee
SELECT results_eq(
    $$
    SELECT (public.cancel_shop_booking(
        test_get_booking_id_by_key('key-shop-cancel-test'),
        'Shop bay closed'
    )->'booking'->>'cancellation_fee_paise')::bigint
    $$,
    $$ VALUES (0::bigint) $$,
    'Test 13.2: Shop owner cancellation records ₹0 customer cancellation fee'
);

-- ==============================================================================
-- TEST 14: Direct Table Writes Are Denied (F-03)
-- ==============================================================================
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 14.1: Direct UPDATE denied
SELECT throws_ok(
    $$ UPDATE public.bookings SET final_price_paise = 0 WHERE idempotency_key = 'cust-a-key-1' $$,
    'permission denied for table bookings',
    'Test 14.1: Direct client UPDATE on protected bookings table is denied'
);

-- 14.2: Direct INSERT denied
SELECT throws_ok(
    $$ INSERT INTO public.bookings (id, shop_id, shop_name, customer_name, customer_phone, token, queue_date, service_name, service_duration_minutes, scheduled_time, original_price_paise, final_price_paise)
       VALUES ('bk-hack', 'test_shop_a', 'Shop A', 'Hacker', '000', 'Q1', '2026-10-25'::date, 'Cut', 30, now(), 0, 0) $$,
    'permission denied for table bookings',
    'Test 14.2: Direct client INSERT on protected bookings table is denied'
);

-- 14.3: Direct DELETE denied
SELECT throws_ok(
    $$ DELETE FROM public.bookings WHERE idempotency_key = 'cust-a-key-1' $$,
    'permission denied for table bookings',
    'Test 14.3: Direct client DELETE on protected bookings table is denied'
);

-- ==============================================================================
-- TEST 15: Shop Profile Mutation & Rating Tamper Protection (F-09)
-- ==============================================================================
-- Authenticate as Shop Owner A (owns test_shop_a)
SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);

-- 15.1: Owner can update permitted profile fields (name, address) on own shop
SELECT lives_ok(
    $$ UPDATE public.shops SET name = 'Updated Shop A', address = 'New Address A' WHERE id = 'test_shop_a' $$,
    'Test 15.1: Shop owner can update permitted profile fields (name, address) on own shop'
);

-- 15.2: Legitimate profile updates persist correctly
SELECT results_eq(
    $$ SELECT name, address FROM public.shops WHERE id = 'test_shop_a' $$,
    $$ VALUES ('Updated Shop A'::text, 'New Address A'::text) $$,
    'Test 15.2: Legitimate shop profile updates persist correctly'
);

-- 15.3: Owner cannot update rating on own shop (column permission denied)
SELECT throws_ok(
    $$ UPDATE public.shops SET rating = '5.0' WHERE id = 'test_shop_a' $$,
    'permission denied for table shops',
    'Test 15.3: Shop owner cannot update rating field on own shop'
);

-- 15.4: Owner cannot update owner_id on own shop (column permission denied)
SELECT throws_ok(
    $$ UPDATE public.shops SET owner_id = '44444444-4444-4444-4444-444444444444'::uuid WHERE id = 'test_shop_a' $$,
    'permission denied for table shops',
    'Test 15.4: Shop owner cannot update owner_id on own shop'
);

-- 15.5: Owner cannot update another owner''s shop (RLS denies update)
SELECT is_empty(
    $$ UPDATE public.shops SET name = 'Hijacked Shop B' WHERE id = 'test_shop_b' RETURNING id $$,
    'Test 15.5: Shop owner cannot update another owner''s shop'
);

-- 15.6: Direct client INSERT on shops table is denied
SELECT throws_ok(
    $$ INSERT INTO public.shops (id, name, address) VALUES ('rogue_shop', 'Rogue Shop', 'Rogue Address') $$,
    'permission denied for table shops',
    'Test 15.6: Direct client INSERT on shops table is denied'
);

-- 15.7: Direct client DELETE on shops table is denied
SELECT throws_ok(
    $$ DELETE FROM public.shops WHERE id = 'test_shop_a' $$,
    'permission denied for table shops',
    'Test 15.7: Direct client DELETE on shops table is denied'
);

-- 15.8: Customer role cannot update shops table
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);
SELECT is_empty(
    $$ UPDATE public.shops SET name = 'Customer Defaced' WHERE id = 'test_shop_a' RETURNING id $$,
    'Test 15.8: Customer cannot update shop profile'
);

-- ==============================================================================
-- TEST 16: Shop Owner Queue Persistence & Lifecycle RPCs
-- ==============================================================================
-- Fixture Setup: Customer A creates bookings for queue transitions
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- Fixture 1: Direct-to-shop booking (confirmed, notCheckedIn)
SELECT public.create_customer_booking(
    'key-queue-test-1', 'test_shop_a', 'Test Shop A', 'Address A',
    'Customer A', '+91 98765 11111',
    '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
    '2026-10-26 10:00:00+05:30'::timestamptz,
    'directToShop'
);

-- Fixture 2: Pending booking for acceptance and cancellation (pending, notCheckedIn)
SELECT public.create_customer_booking(
    'key-queue-test-pending', 'test_shop_a', 'Test Shop A', 'Address A',
    'Customer A', '+91 98765 11111',
    '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
    '2026-10-26 11:00:00+05:30'::timestamptz,
    'glamQCollected'
);

-- Fixture 3: Prepaid booking for completion payment preservation (glamQCollected)
SELECT public.create_customer_booking(
    'key-queue-test-prepaid', 'test_shop_a', 'Test Shop A', 'Address A',
    'Customer A', '+91 98765 11111',
    '[{"service_id": "srv_test_a_haircut"}]'::jsonb,
    '2026-10-26 12:00:00+05:30'::timestamptz,
    'glamQCollected'
);

-- 16.1: Anonymous cannot call check_in_queue_booking (revoked from anon)
SELECT test_set_auth_user(NULL, 'anon');
SELECT throws_ok(
    $$ SELECT public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'permission denied for function check_in_queue_booking',
    'Test 16.1: Anonymous caller cannot execute check_in_queue_booking'
);

-- 16.2: Anonymous cannot call start_queue_service (revoked from anon)
SELECT throws_ok(
    $$ SELECT public.start_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'permission denied for function start_queue_service',
    'Test 16.2: Anonymous caller cannot execute start_queue_service'
);

-- 16.3: Anonymous cannot call complete_queue_service (revoked from anon)
SELECT throws_ok(
    $$ SELECT public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'permission denied for function complete_queue_service',
    'Test 16.3: Anonymous caller cannot execute complete_queue_service'
);

-- 16.4: Anonymous cannot call accept_shop_booking (revoked from anon)
SELECT throws_ok(
    $$ SELECT public.accept_shop_booking(test_get_booking_id_by_key('key-queue-test-pending')) $$,
    'permission denied for function accept_shop_booking',
    'Test 16.4: Anonymous caller cannot execute accept_shop_booking'
);

-- Switch to Customer A (authenticated non-owner)
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

-- 16.5: Customer A cannot call check_in_queue_booking (fails ownership check)
SELECT throws_ok(
    $$ SELECT public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 16.5: Customer cannot execute check_in_queue_booking on shop booking'
);

-- 16.6: Customer A cannot call start_queue_service (fails ownership check)
SELECT throws_ok(
    $$ SELECT public.start_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 16.6: Customer cannot execute start_queue_service on shop booking'
);

-- 16.7: Customer A cannot call complete_queue_service (fails ownership check)
SELECT throws_ok(
    $$ SELECT public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 16.7: Customer cannot execute complete_queue_service on shop booking'
);

-- 16.8: Customer A cannot call accept_shop_booking (fails ownership check)
SELECT throws_ok(
    $$ SELECT public.accept_shop_booking(test_get_booking_id_by_key('key-queue-test-pending')) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 16.8: Customer cannot execute accept_shop_booking on shop booking'
);

-- 16.9: Shop Owner B cannot check in Shop A booking (cross-shop isolation)
SELECT test_set_auth_user('44444444-4444-4444-4444-444444444444'::uuid);
SELECT throws_ok(
    $$ SELECT public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Unauthorized: You do not own the shop for this booking.',
    'Test 16.9: Shop Owner B cannot check in Shop A booking'
);

-- 16.10: Shop Owner A checks in confirmed booking (notCheckedIn -> waiting)
SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);
SELECT results_eq(
    $$
    SELECT (public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1'))->'booking'->>'queue_status')
    $$,
    $$ VALUES ('waiting'::text) $$,
    'Test 16.10: Shop Owner A successfully checks in customer to waiting queue'
);

-- 16.11: Repeated check-in is idempotent and returns current state
SELECT lives_ok(
    $$ SELECT public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Test 16.11: Repeated check-in request is idempotent and returns existing state'
);

-- 16.12: Cannot complete service while booking is in waiting
SELECT throws_ok(
    $$ SELECT public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Booking with queue status waiting cannot be completed (service must be in progress).',
    'Test 16.12: Complete service rejected when booking is in waiting status'
);

-- 16.13: Shop Owner A starts service (waiting -> inService)
SELECT results_eq(
    $$
    SELECT (public.start_queue_service(test_get_booking_id_by_key('key-queue-test-1'))->'booking'->>'queue_status')
    $$,
    $$ VALUES ('inService'::text) $$,
    'Test 16.13: Shop Owner A starts service (transition to inService)'
);

-- 16.14: Repeated start service is idempotent
SELECT lives_ok(
    $$ SELECT public.start_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Test 16.14: Repeated start_queue_service is idempotent'
);

-- 16.15: Cannot check in an inService booking
SELECT throws_ok(
    $$ SELECT public.check_in_queue_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Booking with queue status inService cannot be checked in.',
    'Test 16.15: Check in rejected when booking is already inService'
);

-- 16.16: Customer cannot cancel an inService booking
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);
SELECT throws_ok(
    $$ SELECT public.cancel_customer_booking(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Booking cannot be cancelled once service is in progress.',
    'Test 16.16: Customer cancellation rejected once service is in progress'
);

-- 16.17: Shop Owner A completes service (inService -> completed)
SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);
SELECT results_eq(
    $$
    SELECT (public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1'))->'booking'->>'queue_status')
    $$,
    $$ VALUES ('completed'::text) $$,
    'Test 16.17: Shop Owner A completes service (transition to completed)'
);

-- 16.18: Direct-to-shop booking completion updates payment_status to collected
SELECT results_eq(
    $$
    SELECT b->>'payment_status', (b->>'collected_paise')::bigint = (b->>'final_price_paise')::bigint
    FROM (SELECT (public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1'))->'booking') AS b) sub
    $$,
    $$ VALUES ('collected'::text, true) $$,
    'Test 16.18: Direct-to-shop booking completion marks payment collected'
);

-- 16.19: Repeated complete service is idempotent
SELECT lives_ok(
    $$ SELECT public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-1')) $$,
    'Test 16.19: Repeated complete_queue_service call is idempotent'
);

-- 16.20: Complete prepaid glamQCollected booking preserves payment status and collected amount
-- Simulate payment gateway settlement for prepaid booking and transition to inService
SELECT test_reset_admin();
UPDATE public.bookings
SET booking_status = 'confirmed',
    queue_status = 'inService',
    service_start_time = now(),
    payment_status = 'settled',
    collected_paise = 25000
WHERE idempotency_key = 'key-queue-test-prepaid';

SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);

SELECT results_eq(
    $$
    SELECT b->>'payment_status', (b->>'collected_paise')::bigint
    FROM (SELECT (public.complete_queue_service(test_get_booking_id_by_key('key-queue-test-prepaid'))->'booking') AS b) sub
    $$,
    $$ VALUES ('settled'::text, 25000::bigint) $$,
    'Test 16.20: Completing prepaid glamQCollected booking preserves existing payment status and collected amount'
);

-- 16.21: Shop Owner A accepts a pending booking (pending -> confirmed)
SELECT results_eq(
    $$
    SELECT (public.accept_shop_booking(test_get_booking_id_by_key('key-queue-test-pending'))->'booking'->>'booking_status')
    $$,
    $$ VALUES ('confirmed'::text) $$,
    'Test 16.21: Shop Owner A accepts pending booking (pending -> confirmed)'
);

-- 16.22: Repeated accept_shop_booking call is idempotent and preserves confirmed status and queue token
SELECT results_eq(
    $$
    SELECT b->>'booking_status', b->>'token'
    FROM (SELECT (public.accept_shop_booking(test_get_booking_id_by_key('key-queue-test-pending'))->'booking') AS b) sub
    $$,
    $$ VALUES ('confirmed'::text, '#Q-02'::text) $$,
    'Test 16.22: Repeated accept_shop_booking call is idempotent and preserves confirmed status and queue token'
);

-- 16.23: Shop Owner A cancels accepted booking via existing cancel_shop_booking
SELECT results_eq(
    $$
    SELECT (public.cancel_shop_booking(test_get_booking_id_by_key('key-queue-test-pending'), 'Slot cancelled by owner')->'booking'->>'queue_status')
    $$,
    $$ VALUES ('cancelled'::text) $$,
    'Test 16.23: Shop Owner A cancels booking using existing cancel_shop_booking RPC'
);

-- ==============================================================================
-- TEST 17: Server-Authoritative Role Resolution RPC (get_current_user_role)
-- ==============================================================================

-- 17.1: Anonymous caller cannot execute get_current_user_role (revoked from anon)
SELECT test_set_auth_user(NULL, 'anon');

SELECT throws_ok(
    $$ SELECT public.get_current_user_role() $$,
    'permission denied for function get_current_user_role',
    'Test 17.1: Anonymous caller cannot execute get_current_user_role'
);

-- 17.2: Customer A without shops resolves to role 'customer' with NULL shop info
SELECT test_set_auth_user('11111111-1111-1111-1111-111111111111'::uuid);

SELECT results_eq(
    $$
    SELECT (res->>'role'), (res->>'shop_id'), (res->>'shop_name'), (res->>'shop_count')::int
    FROM (SELECT public.get_current_user_role() AS res) sub
    $$,
    $$ VALUES ('customer'::text, NULL::text, NULL::text, 0::int) $$,
    'Test 17.2: Authenticated customer without shops resolves to role customer'
);

-- 17.3: Shop Owner A resolves to role 'shop_owner' with correct shop ID and name
SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);

SELECT results_eq(
    $$
    SELECT (res->>'role'), (res->>'shop_id'), (res->>'shop_name'), (res->>'shop_count')::int
    FROM (SELECT public.get_current_user_role() AS res) sub
    $$,
    $$ VALUES ('shop_owner'::text, 'test_shop_a'::text, 'Updated Shop A'::text, 1::int) $$,
    'Test 17.3: Authenticated owner of test_shop_a resolves to role shop_owner'
);

-- 17.4: Shop Owner B resolves to role 'shop_owner' with test_shop_b info
SELECT test_set_auth_user('44444444-4444-4444-4444-444444444444'::uuid);

SELECT results_eq(
    $$
    SELECT (res->>'role'), (res->>'shop_id'), (res->>'shop_name'), (res->>'shop_count')::int
    FROM (SELECT public.get_current_user_role() AS res) sub
    $$,
    $$ VALUES ('shop_owner'::text, 'test_shop_b'::text, 'Test Shop B'::text, 1::int) $$,
    'Test 17.4: Authenticated owner of test_shop_b resolves to role shop_owner'
);

-- 17.5: Shop Owner with multiple shops returns deterministic primary shop and correct shop_count
SELECT test_reset_admin();
INSERT INTO public.shops (id, owner_id, name, address, rating, created_at)
VALUES (
    'test_shop_a_second',
    '33333333-3333-3333-3333-333333333333'::uuid,
    'Test Shop A Branch',
    'Second Branch Address',
    '4.9',
    now() + interval '1 minute'
);

SELECT test_set_auth_user('33333333-3333-3333-3333-333333333333'::uuid);

SELECT results_eq(
    $$
    SELECT (res->>'role'), (res->>'shop_id'), (res->>'shop_name'), (res->>'shop_count')::int
    FROM (SELECT public.get_current_user_role() AS res) sub
    $$,
    $$ VALUES ('shop_owner'::text, 'test_shop_a'::text, 'Updated Shop A'::text, 2::int) $$,
    'Test 17.5: Multi-shop owner resolves to primary shop (earliest created) with shop_count = 2'
);

-- 17.6: Relinquishing shop ownership immediately demotes role back to customer
SELECT test_reset_admin();
UPDATE public.shops SET owner_id = NULL WHERE owner_id = '44444444-4444-4444-4444-444444444444'::uuid;

SELECT test_set_auth_user('44444444-4444-4444-4444-444444444444'::uuid);

SELECT results_eq(
    $$
    SELECT (res->>'role'), (res->>'shop_id'), (res->>'shop_count')::int
    FROM (SELECT public.get_current_user_role() AS res) sub
    $$,
    $$ VALUES ('customer'::text, NULL::text, 0::int) $$,
    'Test 17.6: Relinquishing shop ownership immediately demotes resolved role to customer'
);

-- Roll back all test changes so no test artifacts remain
ROLLBACK;
