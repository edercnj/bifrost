-- Seed Data for vanir.emv_aids
-- Source: EMV Book 3 & 4 / ABECS / Card Brand Specifications
-- Profile: "High Trust" Terminal (Conservative Offline Limits)
INSERT INTO vanir.emv_aids (
        aid,
        label,
        application_version_number,
        tac_default,
        tac_denial,
        tac_online,
        cless_tac_default,
        cless_tac_denial,
        cless_tac_online,
        floor_limit,
        threshold_value,
        max_target_percentage,
        cless_floor_limit,
        cless_cvm_limit,
        cless_transaction_limit,
        ddol,
        tdol,
        allow_online_pin,
        allow_offline_pin,
        allow_contactless
    )
VALUES -- Visa Credit
    (
        'A0000000031010',
        'Visa Credit',
        '008C',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        -- Contact TACs (Ref: EMV Book 3)
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        -- Cless TACs (Same as Contact for safety)
        5000,
        -- Floor Limit: R$ 50,00
        20000,
        -- Threshold Random Selection
        20,
        -- Max Target % for Random Selection
        10000,
        -- Cless Floor: R$ 100,00
        20000,
        -- Cless CVM Limit (No PIN): R$ 200,00
        50000,
        -- Cless Max Amount: R$ 500,00
        '9F3704',
        -- DDOL (Short example)
        '9F6304',
        -- TDOL
        TRUE,
        TRUE,
        TRUE
    ),
    -- Visa Electron (Debit)
    (
        'A0000000032010',
        'Visa Electron',
        '008C',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        0,
        -- Floor Limit: R$ 0,00 (Debit always online)
        0,
        0,
        0,
        -- Cless Floor: R$ 0,00
        10000,
        -- Cless CVM Limit: R$ 100,00
        20000,
        -- Cless Max Amount: R$ 200,00
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    ),
    -- Mastercard Credit
    (
        'A0000000041010',
        'Mastercard Credit',
        '0002',
        'FE4000A800',
        '0000000000',
        'FE4004F800',
        -- MC Specific TACs (Zeros to Online)
        'FE4000A800',
        '0000000000',
        'FE4004F800',
        5000,
        20000,
        20,
        10000,
        20000,
        50000,
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    ),
    -- Maestro (Debit)
    (
        'A0000000043060',
        'Maestro',
        '0002',
        'FE4000F800',
        '0000000000',
        'FE4004F800',
        -- Debit TACs (Harder to stay offline)
        'FE4000F800',
        '0000000000',
        'FE4004F800',
        0,
        0,
        0,
        0,
        10000,
        20000,
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    ),
    -- Elo Credit (Using generic / co-badged ID)
    (
        'A00000000305076010',
        'Elo Credit',
        '0001',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        5000,
        20000,
        20,
        10000,
        20000,
        50000,
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    ),
    -- Elo Debit
    (
        'A00000000305076020',
        'Elo Debit',
        '0001',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        'DC4000A800',
        '0010000000',
        'DC4004F800',
        0,
        0,
        0,
        0,
        10000,
        20000,
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    ),
    -- American Express
    (
        'A00000002501',
        'Amex',
        '0001',
        'F000000000',
        '0000000000',
        'F000000000',
        -- Amex logic implies "Always Online" for most cases
        'F000000000',
        '0000000000',
        'F000000000',
        10000,
        50000,
        10,
        -- Higher limits for premium cards
        15000,
        20000,
        100000,
        '9F3704',
        '9F6304',
        TRUE,
        TRUE,
        TRUE
    );