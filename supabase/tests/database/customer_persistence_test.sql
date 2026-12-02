-- ==============================================================================
-- GlamQ Database Test Suite: Customer Account Persistence & RLS Security
-- File: supabase/tests/database/customer_persistence_test.sql
-- Framework: pgTAP (PostgreSQL 15+ / Supabase Test Runner)
-- ==============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap;

SELECT plan(38);

-- ==============================================================================
-- TEST HELPERS
-- ==============================================================================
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

CREATE OR REPLACE FUNCTION test_reset_admin()
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE 'RESET ROLE';
    PERFORM set_config('request.jwt.claims', '', true);
    PERFORM set_config('request.jwt.claim.sub', '', true);
END;
$$;

-- Test UIDs
DO $$
BEGIN
    PERFORM test_reset_admin();
    -- Insert test auth users into auth.users if not present
    INSERT INTO auth.users (id, email)
    VALUES
        ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'customer_a@glamq-test.internal'),
        ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, 'customer_b@glamq-test.internal')
    ON CONFLICT (id) DO NOTHING;

    -- Ensure a test shop exists
    INSERT INTO public.shops (id, name, address, rating)
    VALUES ('test_shop_persisted_1', 'Test Persisted Salon', '100 Test St', '4.9')
    ON CONFLICT (id) DO NOTHING;
END;
$$;

-- ==============================================================================
-- 1. SCHEMA STRUCTURE & PERMISSION HARDENING TESTS (P1)
-- ==============================================================================
SELECT has_table('public', 'customer_saved_shops', 'customer_saved_shops table exists');
SELECT has_table('public', 'customer_addresses', 'customer_addresses table exists');
SELECT has_table('public', 'customer_notification_preferences', 'customer_notification_preferences table exists');

SELECT table_privs_are('public', 'customer_saved_shops', 'anon', ARRAY[]::TEXT[], 'Anon has zero privileges on customer_saved_shops');
SELECT table_privs_are('public', 'customer_addresses', 'anon', ARRAY[]::TEXT[], 'Anon has zero privileges on customer_addresses');
SELECT table_privs_are('public', 'customer_notification_preferences', 'anon', ARRAY[]::TEXT[], 'Anon has zero privileges on customer_notification_preferences');

-- Test that anonymous role is rejected with permission denied (42501) on actual query execution
SELECT test_set_auth_user(NULL, 'anon');

SELECT throws_ok(
    'SELECT * FROM public.customer_saved_shops',
    '42501',
    NULL,
    'Anon cannot SELECT from customer_saved_shops'
);

SELECT throws_ok(
    'SELECT * FROM public.customer_addresses',
    '42501',
    NULL,
    'Anon cannot SELECT from customer_addresses'
);

SELECT throws_ok(
    'SELECT * FROM public.customer_notification_preferences',
    '42501',
    NULL,
    'Anon cannot SELECT from customer_notification_preferences'
);

SELECT throws_ok(
    'SELECT public.set_customer_default_address(''11111111-0000-0000-0000-000000000001''::uuid)',
    '42501',
    NULL,
    'Anon cannot EXECUTE set_customer_default_address'
);

-- Test that authenticated role CANNOT truncate tables (P1 least privilege)
SELECT test_set_auth_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid);

SELECT throws_ok(
    'TRUNCATE public.customer_saved_shops',
    '42501',
    NULL,
    'Authenticated role cannot TRUNCATE customer_saved_shops'
);

SELECT throws_ok(
    'TRUNCATE public.customer_addresses',
    '42501',
    NULL,
    'Authenticated role cannot TRUNCATE customer_addresses'
);

SELECT throws_ok(
    'TRUNCATE public.customer_notification_preferences',
    '42501',
    NULL,
    'Authenticated role cannot TRUNCATE customer_notification_preferences'
);

-- ==============================================================================
-- 2. SAVED SHOPS PERSISTENCE, DUPLICATE PREVENTION & RLS
-- ==============================================================================
-- Customer A saves a shop
INSERT INTO public.customer_saved_shops (customer_id, shop_id)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'test_shop_persisted_1');

SELECT results_eq(
    'SELECT shop_id FROM public.customer_saved_shops WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid',
    ARRAY['test_shop_persisted_1'::text],
    'Customer A can read their saved shop'
);

-- Duplicate prevention: Inserting same shop for Customer A must fail with unique constraint violation
SELECT throws_ok(
    'INSERT INTO public.customer_saved_shops (customer_id, shop_id) VALUES (''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid, ''test_shop_persisted_1'')',
    '23505',
    NULL,
    'Duplicate favorite insertion throws unique constraint violation'
);

-- RLS Isolation: Test as Customer B
SELECT test_set_auth_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid);

SELECT is_empty(
    'SELECT * FROM public.customer_saved_shops',
    'Customer B cannot see Customer A saved shops'
);

SELECT lives_ok(
    'DELETE FROM public.customer_saved_shops WHERE shop_id = ''test_shop_persisted_1''',
    'Customer B delete attempt executes without error'
);

-- Switch back to Customer A to verify shop was NOT deleted
SELECT test_set_auth_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid);

SELECT results_eq(
    'SELECT count(*)::integer FROM public.customer_saved_shops WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid',
    ARRAY[1],
    'Customer A saved shop remains intact after Customer B delete attempt'
);

-- Customer A can remove their own saved shop
DELETE FROM public.customer_saved_shops
WHERE customer_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid AND shop_id = 'test_shop_persisted_1';

SELECT is_empty(
    'SELECT * FROM public.customer_saved_shops WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid',
    'Customer A can delete their saved shop'
);

-- ==============================================================================
-- 3. CUSTOMER ADDRESSES PERSISTENCE, DEFAULT CONSTRAINTS, RPC & DELETION (P1, P3, P4)
-- ==============================================================================
-- Customer A inserts address 1 as default
INSERT INTO public.customer_addresses (
    id, customer_id, label, address_type, recipient_name, recipient_phone, address_line1, city, state, postal_code, is_default
) VALUES (
    '11111111-0000-0000-0000-000000000001'::uuid,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    'Home',
    'home',
    'Jerry A',
    '+91 98765 00001',
    '123 Green Avenue',
    'Gurugram',
    'Haryana',
    '122001',
    true
);

SELECT results_eq(
    'SELECT label, is_default FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000001''::uuid',
    'VALUES (''Home''::text, true::boolean)',
    'Customer A can insert address 1 as default'
);

-- Customer A inserts address 2 as default: trigger unsets address 1
INSERT INTO public.customer_addresses (
    id, customer_id, label, address_type, recipient_name, recipient_phone, address_line1, city, state, postal_code, is_default
) VALUES (
    '11111111-0000-0000-0000-000000000002'::uuid,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    'Work',
    'work',
    'Jerry A',
    '+91 98765 00001',
    '456 Cyber City',
    'Gurugram',
    'Haryana',
    '122002',
    true
);

SELECT results_eq(
    'SELECT is_default FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000001''::uuid',
    ARRAY[false],
    'Trigger automatically unsets address 1 as default when address 2 becomes default'
);

SELECT results_eq(
    'SELECT is_default FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000002''::uuid',
    ARRAY[true],
    'Address 2 is successfully marked as default'
);

-- Verify at most one default exists for Customer A
SELECT results_eq(
    'SELECT count(*)::integer FROM public.customer_addresses WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid AND is_default = true',
    ARRAY[1],
    'Exactly one default address exists for Customer A'
);

-- Customer A uses serialized RPC set_customer_default_address to switch default back to address 1 (P4)
SELECT lives_ok(
    'SELECT public.set_customer_default_address(''11111111-0000-0000-0000-000000000001''::uuid)',
    'Customer A can execute serialized set_customer_default_address RPC'
);

SELECT results_eq(
    'SELECT is_default FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000001''::uuid',
    ARRAY[true],
    'RPC successfully switched default back to address 1'
);

-- RPC rejects NULL address_id (P4)
SELECT throws_ok(
    'SELECT public.set_customer_default_address(NULL::uuid)',
    '22004',
    NULL,
    'RPC throws 22004 on NULL address ID'
);

-- RLS Isolation on Addresses: Test as Customer B
SELECT test_set_auth_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid);

SELECT is_empty(
    'SELECT * FROM public.customer_addresses',
    'Customer B cannot view Customer A addresses'
);

SELECT throws_ok(
    'SELECT public.set_customer_default_address(''11111111-0000-0000-0000-000000000001''::uuid)',
    'P0002',
    NULL,
    'Customer B cannot set default on Customer A address'
);

-- Check Constraints Verification (P1)
SELECT test_set_auth_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid);

SELECT throws_ok(
    'INSERT INTO public.customer_addresses (customer_id, label, address_type, recipient_name, recipient_phone, address_line1, city, state, postal_code)
     VALUES (''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid, ''Gym'', ''gym'', ''Jerry'', ''+91 98765 00001'', ''789 Sector 15'', ''Gurugram'', ''Haryana'', ''122001'')',
    '23514',
    NULL,
    'Invalid address_type throws check constraint violation (23514)'
);

SELECT throws_ok(
    'INSERT INTO public.customer_addresses (customer_id, label, address_type, recipient_name, recipient_phone, address_line1, city, state, postal_code)
     VALUES (''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid, ''   '', ''home'', ''Jerry'', ''+91 98765 00001'', ''789 Sector 15'', ''Gurugram'', ''Haryana'', ''122001'')',
    '23514',
    NULL,
    'Empty or whitespace label throws check constraint violation (23514)'
);

SELECT throws_ok(
    'INSERT INTO public.customer_addresses (customer_id, label, address_type, recipient_name, recipient_phone, address_line1, city, state, postal_code)
     VALUES (''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid, ''Gym'', ''other'', ''Jerry'', ''12345'', ''789 Sector 15'', ''Gurugram'', ''Haryana'', ''122001'')',
    '23514',
    NULL,
    'Short recipient phone (< 7 chars) throws check constraint violation (23514)'
);

-- Default Address Deletion Behavior (P3): Deleting default address 1
SELECT lives_ok(
    'DELETE FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000001''::uuid',
    'Customer A can delete their default address'
);

SELECT results_eq(
    'SELECT is_default FROM public.customer_addresses WHERE id = ''11111111-0000-0000-0000-000000000002''::uuid',
    ARRAY[false],
    'Remaining address 2 is NOT automatically promoted; retains its persisted is_default = false'
);

SELECT results_eq(
    'SELECT count(*)::integer FROM public.customer_addresses WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid AND is_default = true',
    ARRAY[0],
    'Zero default addresses exist for Customer A after deleting default address'
);

-- Clean up remaining address
DELETE FROM public.customer_addresses WHERE id = '11111111-0000-0000-0000-000000000002'::uuid;

-- ==============================================================================
-- 4. NOTIFICATION PREFERENCES PERSISTENCE & RLS
-- ==============================================================================
-- Customer A inserts notification preferences
INSERT INTO public.customer_notification_preferences (
    customer_id, booking_confirmations, appointment_reminders, turn_approaching_alerts, promotional_updates, email_receipts
) VALUES (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    true,
    true,
    true,
    true,
    false
);

SELECT results_eq(
    'SELECT promotional_updates, email_receipts FROM public.customer_notification_preferences WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid',
    'VALUES (true::boolean, false::boolean)',
    'Customer A can save notification preferences'
);

-- Customer A updates notification preferences
UPDATE public.customer_notification_preferences
SET promotional_updates = false, email_receipts = true
WHERE customer_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid;

SELECT results_eq(
    'SELECT promotional_updates, email_receipts FROM public.customer_notification_preferences WHERE customer_id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid',
    'VALUES (false::boolean, true::boolean)',
    'Customer A can update notification preferences'
);

-- Customer B RLS isolation
SELECT test_set_auth_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid);

SELECT is_empty(
    'SELECT * FROM public.customer_notification_preferences',
    'Customer B cannot view Customer A notification preferences'
);

SELECT throws_ok(
    'INSERT INTO public.customer_notification_preferences (customer_id, promotional_updates) VALUES (''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''::uuid, true)',
    '42501',
    NULL,
    'Customer B cannot insert notification preferences for Customer A'
);

SELECT * FROM finish();
ROLLBACK;
