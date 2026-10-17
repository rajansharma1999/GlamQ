-- ==============================================================================
-- GlamQ Database Test Suite: Secure Administrative Shop Application Review Workflow
-- File: supabase/tests/database/shop_application_admin_review_test.sql
-- Framework: pgTAP (PostgreSQL 15+ / Supabase Test Runner)
-- ==============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap;

SELECT plan(28);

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
-- Admin: 99999999-9999-4999-8999-999999999999
-- Applicant 1: 44444444-4444-4444-8444-444444444444
-- Applicant 2: 55555555-5555-4555-8555-555555555555
-- Customer (unauthorized): 66666666-6666-4666-8666-666666666666
DO $$
BEGIN
    PERFORM test_reset_admin();
    INSERT INTO auth.users (id, email)
    VALUES
        ('99999999-9999-4999-8999-999999999999'::uuid, 'admin@glamq-platform.internal'),
        ('44444444-4444-4444-8444-444444444444'::uuid, 'applicant1@glamq-test.internal'),
        ('55555555-5555-4555-8555-555555555555'::uuid, 'applicant2@glamq-test.internal'),
        ('66666666-6666-4666-8666-666666666666'::uuid, 'regular_customer@glamq-test.internal')
    ON CONFLICT (id) DO NOTHING;

    -- Provision Admin in platform_admins
    INSERT INTO public.platform_admins (user_id, role)
    VALUES ('99999999-9999-4999-8999-999999999999'::uuid, 'super_admin')
    ON CONFLICT (user_id) DO NOTHING;
END;
$$;

-- 1. SCHEMA VERIFICATION
SELECT has_table('public', 'platform_admins', 'public.platform_admins table exists');
SELECT has_column('public', 'platform_admins', 'user_id', 'user_id column exists in platform_admins');
SELECT has_column('public', 'platform_admins', 'role', 'role column exists in platform_admins');

-- 2. SERVER-AUTHORITATIVE ROLE RESOLUTION FOR ADMIN
SELECT test_set_auth_user('99999999-9999-4999-8999-999999999999'::uuid, 'authenticated');

SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'admin',
    'Provisioned platform admin resolves server-authoritatively to role "admin"'
);

-- Regular customer resolves to 'customer'
SELECT test_set_auth_user('66666666-6666-4666-8666-666666666666'::uuid, 'authenticated');

SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'customer',
    'Ordinary user without admin record resolves to role "customer"'
);

-- 3. APPLICANT 1 SUBMITS APPLICATION
SELECT test_set_auth_user('44444444-4444-4444-8444-444444444444'::uuid, 'authenticated');

SELECT lives_ok(
    $$
    SELECT public.submit_shop_application(
        'Aakash Mehra',
        '9876500044',
        'aakash@salon.com',
        'Mehra Hair Studio',
        'Salon',
        '77 Indiranagar 100ft Road, Bangalore',
        '09:00 AM - 08:00 PM, Tue-Sun',
        '[{"name": "Deluxe Haircut", "category": "Salon", "price_paise": 50000, "duration_minutes": 35}]'::jsonb,
        '{"doc_type": "GSTIN", "doc_number": "29AAAAA0000A1Z5"}'::jsonb
    )
    $$,
    'Applicant 1 submits application successfully'
);

-- Check role remains 'customer' while pending
SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'customer',
    'Pending applicant 1 remains customer and cannot access shop-owner portal'
);

-- 4. UNAUTHORIZED USER ATTEMPTS TO LIST APPLICATIONS
-- Anonymous caller cannot call get_admin_shop_applications
SELECT test_set_auth_user(NULL, 'anon');

SELECT throws_ok(
    $$ SELECT public.get_admin_shop_applications() $$,
    '42501',
    NULL,
    'Anonymous user cannot execute get_admin_shop_applications'
);

-- Ordinary authenticated customer (not admin) cannot list applications
SELECT test_set_auth_user('66666666-6666-4666-8666-666666666666'::uuid, 'authenticated');

SELECT throws_ok(
    $$ SELECT public.get_admin_shop_applications() $$,
    '42501',
    'Access denied: Caller is not an authorized administrator.',
    'Ordinary authenticated customer is blocked from get_admin_shop_applications (42501)'
);

SELECT is_empty(
    $$ SELECT * FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid $$,
    'Ordinary customer cannot view other applicant applications via direct SELECT (RLS)'
);

-- 5. UNAUTHORIZED USER ATTEMPTS TO REVIEW APPLICATION
SELECT throws_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid LIMIT 1),
        'approved'
    )
    $$,
    '42501',
    'Access denied: Caller is not an authorized administrator.',
    'Ordinary user cannot execute admin_review_shop_application (42501)'
);

-- Applicant cannot review own application
SELECT test_set_auth_user('44444444-4444-4444-8444-444444444444'::uuid, 'authenticated');

SELECT throws_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid LIMIT 1),
        'approved'
    )
    $$,
    '42501',
    'Access denied: Caller is not an authorized administrator.',
    'Applicant cannot review own application via admin_review_shop_application'
);

-- 6. AUTHORIZED PLATFORM ADMIN LISTS APPLICATIONS
SELECT test_set_auth_user('99999999-9999-4999-8999-999999999999'::uuid, 'authenticated');

SELECT isnt(
    (SELECT jsonb_array_length(public.get_admin_shop_applications())),
    0,
    'Authorized platform admin can view applications in queue'
);

-- 7. REJECTION REQUIRES A REASON
SELECT throws_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid LIMIT 1),
        'rejected',
        ''
    )
    $$,
    'Rejection reason is required when rejecting an application.',
    'Empty rejection reason is rejected with validation error'
);

-- 8. APPLICANT 2 SUBMITS APPLICATION (TO TEST REJECTION & RESUBMISSION)
SELECT test_set_auth_user('55555555-5555-4555-8555-555555555555'::uuid, 'authenticated');

SELECT lives_ok(
    $$
    SELECT public.submit_shop_application(
        'Deepa Nair',
        '9876500055',
        'deepa@barber.com',
        'Classic Shave Lounge',
        'Barber',
        '15 MG Road, Bangalore',
        '09:00 AM - 08:00 PM, Daily'
    )
    $$,
    'Applicant 2 submits application'
);

-- Admin rejects Applicant 2 with a valid reason
SELECT test_set_auth_user('99999999-9999-4999-8999-999999999999'::uuid, 'authenticated');

SELECT lives_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '55555555-5555-4555-8555-555555555555'::uuid LIMIT 1),
        'rejected',
        'GST certificate image is unreadable. Please re-upload a clear copy.'
    )
    $$,
    'Admin successfully rejects application with valid reason'
);

-- Check status and reviewer recorded
SELECT is(
    (SELECT status FROM public.shop_applications WHERE owner_id = '55555555-5555-4555-8555-555555555555'::uuid),
    'rejected',
    'Applicant 2 application status is "rejected"'
);

SELECT is(
    (SELECT rejection_reason FROM public.shop_applications WHERE owner_id = '55555555-5555-4555-8555-555555555555'::uuid),
    'GST certificate image is unreadable. Please re-upload a clear copy.',
    'Rejection reason is accurately recorded'
);

SELECT is(
    (SELECT reviewed_by FROM public.shop_applications WHERE owner_id = '55555555-5555-4555-8555-555555555555'::uuid),
    '99999999-9999-4999-8999-999999999999'::uuid,
    'reviewed_by matches the reviewing administrator UID'
);

-- 9. ADMIN APPROVES APPLICANT 1
SELECT lives_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid LIMIT 1),
        'approved'
    )
    $$,
    'Admin successfully approves Applicant 1 application'
);

-- Check status is approved and approved_shop_id is populated
SELECT is(
    (SELECT status FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid),
    'approved',
    'Application status transitioned to "approved"'
);

SELECT isnt(
    (SELECT approved_shop_id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid),
    NULL,
    'approved_shop_id is populated'
);

-- Exactly one shop created in public.shops with owner_id = Applicant 1
SELECT is(
    (SELECT count(*)::integer FROM public.shops WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid),
    1,
    'Exactly one shop row is created in public.shops for applicant'
);

-- Services were atomically seeded into public.services
SELECT is(
    (SELECT count(*)::integer FROM public.services WHERE shop_id = (SELECT approved_shop_id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid)),
    1,
    'Proposed services seeded atomically into public.services'
);

SELECT is(
    (SELECT name FROM public.services WHERE shop_id = (SELECT approved_shop_id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid) LIMIT 1),
    'Deluxe Haircut',
    'Seeded service name matches proposed service'
);

-- 10. APPLICANT 1 ROLE ELEVATES TO SHOP OWNER
SELECT test_set_auth_user('44444444-4444-4444-8444-444444444444'::uuid, 'authenticated');

SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'shop_owner',
    'Applicant 1 role resolves to "shop_owner" after approval'
);

-- 11. DUPLICATE AND CONCURRENT APPROVAL ATTEMPTS CANNOT PROVISION DUPLICATE SHOPS
SELECT test_set_auth_user('99999999-9999-4999-8999-999999999999'::uuid, 'authenticated');

SELECT throws_ok(
    $$
    SELECT public.admin_review_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid LIMIT 1),
        'approved'
    )
    $$,
    'Application has already been approved.',
    'Repeated or duplicate approval attempt is rejected'
);

-- Verify shop count remains strictly 1
SELECT is(
    (SELECT count(*)::integer FROM public.shops WHERE owner_id = '44444444-4444-4444-8444-444444444444'::uuid),
    1,
    'Shop count remains strictly 1 (no duplicate shop created on repeated action)'
);

ROLLBACK;
