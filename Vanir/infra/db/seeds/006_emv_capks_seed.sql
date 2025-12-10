-- Seed Data for vanir.emv_capks
-- Source: Test Environment Keys (Placeholders)
-- REAL KEYS MUST NEVER BE SEEDED IN GIT. THESE ARE FOR DEV/TEST ONLY.
INSERT INTO vanir.emv_capks (
        rid,
        key_index,
        modulus,
        exponent,
        checksum,
        expiry_date,
        hash_algorithm,
        public_key_algorithm
    )
VALUES -- Visa CA Public Key (Test) - Source: Visa VSDC Test Guide
    (
        'A000000003',
        '52',
        -- RID + Index
        'C94383D68097C071C013067175519B916B88B46C37F6F809B93A8B7423B8612140685C5D23053D93F300971617357423D05315DA8817757913A17B0703C7AE6F',
        -- Modulus (Sample 1024-bit)
        '03',
        -- Exponent
        'd83135b54aCC9c336592285153291585973e4453',
        -- SHA-1 Checksum
        '2030-12-31',
        -- Expiry
        1,
        -- SHA-1
        1 -- RSA
    ),
    -- Mastercard CA Public Key (Test) - Source: M/Chip Test Guide
    (
        'A000000004',
        '92',
        'B1CD250486016C502C6E601C9C8935A42E41C10D6F18B4E38392576202416DB4811F1D8C1239EFD21B8B41D86F214902095C249303531F1C1D8408101452D325',
        -- Modulus
        '03',
        '5960d75471887e24683528438150499298150529',
        '2030-12-31',
        1,
        1
    ),
    -- American Express CA Public Key (Test)
    (
        'A000000025',
        'F2',
        '92837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492837492',
        -- Placeholder
        '010001',
        -- 65537
        'abcdef1234567890abcdef1234567890abcdef12',
        '2030-12-31',
        1,
        1
    );