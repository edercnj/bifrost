-- Seed Data for vanir.mcc_codes
-- Source: ISO 18245 / Card Brand Standards
-- Categories: Retail, Airline, Car Rental, Hotel, Service, etc.
INSERT INTO vanir.mcc_codes (mcc_code, description, category_type)
VALUES -- Agricultural Services
    ('0742', 'Veterinary Services', 'Service'),
    ('0763', 'Agricultural Cooperatives', 'Service'),
    (
        '0780',
        'Landscaping and Horticultural Services',
        'Service'
    ),
    -- Contracted Services
    (
        '1520',
        'General Contractors - Residential and Commercial',
        'Service'
    ),
    (
        '1711',
        'Heating, Plumbing, Air Conditioning Contractors',
        'Service'
    ),
    ('1731', 'Electrical Contractors', 'Service'),
    -- Airlines (Selected Major)
    ('3000', 'United Airlines', 'Airline'),
    ('3001', 'American Airlines', 'Airline'),
    ('3005', 'British Airways', 'Airline'),
    ('3008', 'Lufthansa', 'Airline'),
    ('3021', 'Air Canada', 'Airline'),
    ('3047', 'TAP (Air Portugal)', 'Airline'),
    ('3066', 'Qatar Airways', 'Airline'),
    ('3256', 'Alaska Airlines', 'Airline'),
    -- Car Rental
    ('3351', 'Affiliated Auto Rental', 'Car Rental'),
    ('3352', 'American International', 'Car Rental'),
    ('3353', 'Brooks Rent-A-Car', 'Car Rental'),
    ('3393', 'National Car Rental', 'Car Rental'),
    ('3405', 'Enterprise Rent-A-Car', 'Car Rental'),
    ('3441', 'Advantage Rent A Car', 'Car Rental'),
    -- Lodging / Hotels
    ('3501', 'Holiday Inns', 'Hotel'),
    ('3502', 'Best Western Hotels', 'Hotel'),
    ('3503', 'Sheraton Hotels', 'Hotel'),
    ('3504', 'Hilton Hotels', 'Hotel'),
    ('3509', 'Marriott Hotels', 'Hotel'),
    ('3515', 'Rodeway Inns', 'Hotel'),
    -- Transportation
    (
        '4111',
        'Transportation - Suburban and Local Commuter Passenger, including Ferries',
        'Transportation'
    ),
    ('4112', 'Passenger Railways', 'Transportation'),
    (
        '4121',
        'Taxicabs and Limousines',
        'Transportation'
    ),
    ('4131', 'Bus Lines', 'Transportation'),
    (
        '4214',
        'Motor Freight Carriers and Trucking',
        'Transportation'
    ),
    (
        '4215',
        'Courier Services - Air and Ground, Freight Forwarders',
        'Transportation'
    ),
    ('4411', 'Cruise Lines', 'Transportation'),
    (
        '4722',
        'Travel Agencies and Tour Operations',
        'Transportation'
    ),
    (
        '4789',
        'Transportation Services, Not Elsewhere Classified',
        'Transportation'
    ),
    -- Utilities
    (
        '4812',
        'Telecommunications Equipment including telephone sales',
        'Utility'
    ),
    ('4814', 'Fast Food Restaurants', 'Retail'),
    -- Often misclassified, standard is Retail/Food
    (
        '4816',
        'Computer Network/Information Services',
        'Service'
    ),
    ('4829', 'Wire Transfer Money Orders', 'Service'),
    (
        '4899',
        'Cable, Satellite, and Other Pay Television and Radio Services',
        'Utility'
    ),
    (
        '4900',
        'Utilities - Electric, Gas, Sanitary, Water',
        'Utility'
    ),
    -- Retail / Stores
    (
        '5045',
        'Computers, Computer Peripheral Equipment, Software',
        'Retail'
    ),
    (
        '5192',
        'Books, Periodicals, and Newspapers',
        'Retail'
    ),
    ('5200', 'Home Supply Warehouse Stores', 'Retail'),
    ('5300', 'Wholesale Clubs', 'Retail'),
    ('5311', 'Department Stores', 'Retail'),
    ('5411', 'Grocery Stores, Supermarkets', 'Retail'),
    (
        '5499',
        'Misc. Food Stores - Convenience Stores and Specialty Markets',
        'Retail'
    ),
    (
        '5511',
        'Car and Truck Dealers (New and Used)',
        'Retail'
    ),
    (
        '5533',
        'Automotive Parts, Accessories Stores',
        'Retail'
    ),
    (
        '5541',
        'Service Stations ( with or without ancillary services)',
        'Retail'
    ),
    ('5542', 'Automated Fuel Dispensers', 'Retail'),
    (
        '5611',
        'Men''s and Boy''s Clothing and Accessories Stores',
        'Retail'
    ),
    ('5651', 'Family Clothing Stores', 'Retail'),
    ('5661', 'Shoe Stores', 'Retail'),
    (
        '5691',
        'Men''s and Women''s Clothing Stores',
        'Retail'
    ),
    (
        '5712',
        'Furniture, Home Furnishings, and Equipment Stores, Except Appliances',
        'Retail'
    ),
    ('5722', 'Household Appliance Stores', 'Retail'),
    ('5732', 'Electronic Sales', 'Retail'),
    ('5811', 'Caterers', 'Service'),
    (
        '5812',
        'Eating places and Restaurants',
        'Retail'
    ),
    (
        '5813',
        'Drinking Places (Alcoholic Beverages), Bars, Taverns, Cocktail lounges, Nightclubs and Discotheques',
        'Retail'
    ),
    ('5814', 'Fast Food Restaurants', 'Retail'),
    ('5912', 'Drug Stores and Pharmacies', 'Retail'),
    (
        '5921',
        'Package Stores - Beer, Wine, and Liquor',
        'Retail'
    ),
    ('5941', 'Sporting Goods Stores', 'Retail'),
    ('5942', 'Book Stores', 'Retail'),
    (
        '5999',
        'Miscellaneous and Specialty Retail Stores',
        'Retail'
    ),
    -- Services
    (
        '6010',
        'Financial Institutions - Manual Cash Disbursements',
        'Service'
    ),
    (
        '6011',
        'Financial Institutions - Automated Cash Disbursements',
        'Service'
    ),
    (
        '6012',
        'Financial Institutions - Merchandise and Services',
        'Service'
    ),
    (
        '6300',
        'Insurance Sales, Underwriting, and Premiums',
        'Service'
    ),
    ('6513', 'Real Estate Settings', 'Service'),
    (
        '7011',
        'Lodging - Hotels, Motels, Resorts, Central Reservation Services (Not Elsewhere Classified)',
        'Hotel'
    ),
    (
        '7210',
        'Laundry, Cleaning, and Garment Services',
        'Service'
    ),
    ('7230', 'Beauty and Barber Shops', 'Service'),
    ('7298', 'Health and Beauty Spas', 'Service'),
    ('7311', 'Advertising Services', 'Service'),
    (
        '7349',
        'Cleaning and Maintenance, Janitorial Services',
        'Service'
    ),
    (
        '7372',
        'Computer Programming, Data Processing, and Integrated Systems Design Services',
        'Service'
    ),
    (
        '7399',
        'Business Services, Not Elsewhere Classified',
        'Service'
    ),
    ('7512', 'Car Rental Agencies', 'Car Rental'),
    (
        '7523',
        'Automobile Parking Lots and Garages',
        'Service'
    ),
    -- Medical
    (
        '8011',
        'Doctors and Physicians (Not Elsewhere Classified)',
        'Medical'
    ),
    ('8021', 'Dentists and Orthodontists', 'Medical'),
    ('8062', 'Hospitals', 'Medical'),
    (
        '8099',
        'Medical Services and Health Practitioners (Not Elsewhere Classified)',
        'Medical'
    ),
    -- Education / Gov
    (
        '8211',
        'Elementary and Secondary Schools',
        'Education'
    ),
    (
        '8220',
        'Colleges, Universities, Professional Schools, and Junior Colleges',
        'Education'
    ),
    (
        '9211',
        'Court Costs, including Alimony and Child Support',
        'Government'
    ),
    ('9222', 'Fines', 'Government'),
    ('9311', 'Tax Payments', 'Government'),
    (
        '9399',
        'Government Services (Not Elsewhere Classified)',
        'Government'
    );