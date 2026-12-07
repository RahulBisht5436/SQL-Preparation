-- =============================================================================
-- ShopSphere practice database - seed data
-- Small and hand-written on purpose: you should be able to verify any answer by eye.
-- Several rows exist specifically to expose NULL, join and aggregation traps.
-- =============================================================================

INSERT INTO departments (department_id, name, location) VALUES
    (1, 'Executive',   'Mumbai'),
    (2, 'Engineering', 'Bengaluru'),
    (3, 'Sales',       'Mumbai'),
    (4, 'Marketing',   'Mumbai'),
    (5, 'Finance',     'Delhi'),
    (6, 'Legal',       NULL);          -- no employees, no location

INSERT INTO employees
    (employee_id, first_name, last_name, email, department_id, manager_id, job_title, salary, hire_date, commission_pct)
VALUES
    ( 1, 'Aarav',   'Sharma',   'aarav.sharma@shopsphere.com',    1, NULL, 'Chief Executive Officer', 250000.00, '2015-01-10', NULL),
    ( 2, 'Priya',   'Iyer',     'priya.iyer@shopsphere.com',      2,    1, 'VP Engineering',          180000.00, '2016-03-15', NULL),
    ( 3, 'Rohan',   'Mehta',    'rohan.mehta@shopsphere.com',     2,    2, 'Senior Engineer',         120000.00, '2018-07-01', NULL),
    ( 4, 'Sneha',   'Kapoor',   'sneha.kapoor@shopsphere.com',    2,    2, 'Software Engineer',        95000.00, '2020-02-17', NULL),
    ( 5, 'Vikram',  'Singh',    'vikram.singh@shopsphere.com',    2,    3, 'Software Engineer',        90000.00, '2021-09-06', NULL),
    ( 6, 'Ananya',  'Reddy',    'ananya.reddy@shopsphere.com',    2,    3, 'Junior Engineer',          65000.00, '2023-01-09', NULL),
    ( 7, 'Karan',   'Malhotra', 'karan.malhotra@shopsphere.com',  3,    1, 'Head of Sales',           150000.00, '2016-11-21', 0.05),
    ( 8, 'Meera',   'Nair',     'meera.nair@shopsphere.com',      3,    7, 'Account Executive',        70000.00, '2019-04-08', 0.10),
    ( 9, 'Arjun',   'Patel',    'arjun.patel@shopsphere.com',     3,    8, 'Account Executive',        72000.00, '2020-06-15', 0.10),   -- earns more than his manager
    (10, 'Divya',   'Joshi',    'divya.joshi@shopsphere.com',     3,    7, 'Sales Associate',          48000.00, '2022-08-01', 0.08),
    (11, 'Rahul',   'Verma',    'rahul.verma@shopsphere.com',     3,    7, 'Sales Associate',          48000.00, '2023-03-13', NULL),
    (12, 'Kavya',   'Menon',    'kavya.menon@shopsphere.com',     4,    1, 'Marketing Manager',       110000.00, '2017-05-22', NULL),
    (13, 'Nikhil',  'Rao',      'nikhil.rao@shopsphere.com',      4,   12, 'Content Strategist',       62000.00, '2021-10-04', NULL),
    (14, 'Ishita',  'Bose',     'ishita.bose@shopsphere.com',     5,    1, 'Finance Manager',         115000.00, '2017-08-14', NULL),
    (15, 'Aditya',  'Kulkarni', 'aditya.kulkarni@shopsphere.com', 5,   14, 'Accountant',               58000.00, '2022-01-03', NULL),
    (16, 'Tanvi',   'Desai',    'tanvi.desai@shopsphere.com',  NULL,    2, 'Contract Engineer',        85000.00, '2024-02-05', NULL);

INSERT INTO customers
    (customer_id, first_name, last_name, email, city, country, signup_date, referred_by_customer_id)
VALUES
    ( 1, 'Amit',    'Kumar',     'amit.kumar@gmail.com',     'Mumbai',        'India',     '2023-01-05', NULL),
    ( 2, 'Neha',    'Gupta',     'Neha.Gupta@Gmail.com',     'Delhi',         'India',     '2023-01-18', 1),
    ( 3, 'John',    'Smith',     'john.smith@outlook.com',   'New York',      'USA',       '2023-02-02', NULL),
    ( 4, 'Emily',   'Johnson',   'emily.j@yahoo.com',        'San Francisco', 'USA',       '2023-02-20', 3),
    ( 5, 'Rajesh',  'Iyer',      'rajesh.iyer@gmail.com',    'Bengaluru',     'India',     '2023-03-11', NULL),
    ( 6, 'Sophie',  'Brown',     'sophie.brown@gmail.com',   'London',        'UK',        '2023-03-30', NULL),
    ( 7, 'Wei',     'Chen',      'wei.chen@gmail.com',       'Singapore',     'Singapore', '2023-04-14', NULL),
    ( 8, 'Fatima',  'Khan',      'fatima.khan@hotmail.com',  'Dubai',         'UAE',       '2023-05-02', NULL),
    ( 9, 'Amit',    'Shah',      'amit.shah@gmail.com',      'Ahmedabad',     'India',     '2023-05-19', 1),
    (10, 'Pooja',   'Nair',      'pooja.nair@gmail.com',     NULL,            'India',     '2023-06-07', 2),
    (11, 'Michael', 'Davis',     'm.davis@gmail.com',        'Chicago',       'USA',       '2023-07-01', NULL),
    (12, 'Olivia',  'Wilson',    'olivia.wilson@gmail.com',  'Manchester',    'UK',        '2023-08-15', 6),
    (13, 'Sanjay',  'Gupta',     'sanjay.gupta@yahoo.com',   'Mumbai',        'India',     '2023-09-09', NULL),
    (14, 'Lakshmi', 'Pillai',    'lakshmi.p@gmail.com',      'Chennai',       'India',     '2023-10-21', 5),
    (15, 'David',   'Lee',       'david.lee@outlook.com',    NULL,            'USA',       '2023-11-30', NULL),
    (16, 'Ayesha',  'Siddiqui',  'ayesha.s@gmail.com',       'Hyderabad',     'India',     '2024-01-12', NULL),
    (17, 'James',   'Taylor',    'james.taylor@gmail.com',   'London',        'UK',        '2024-02-08', NULL),
    (18, 'Ritu',    'Saxena',    'ritu.saxena@gmail.com',    'Pune',          'India',     '2024-04-03', 13),
    (19, 'Carlos',  'Garcia',    'carlos.g@gmail.com',       'Austin',        'USA',       '2024-05-27', NULL),
    (20, 'Anjali',  'Das',       'anjali.das@gmail.com',     'Kolkata',       'India',     '2024-06-30', NULL);

INSERT INTO categories (category_id, name, parent_category_id) VALUES
    (1, 'Electronics',    NULL),
    (2, 'Computers',      1),
    (3, 'Mobile Phones',  1),
    (4, 'Accessories',    1),
    (5, 'Home & Kitchen', NULL),
    (6, 'Appliances',     5),
    (7, 'Books',          NULL),
    (8, 'Toys',           NULL);       -- no products

INSERT INTO products
    (product_id, name, category_id, unit_price, unit_cost, stock_qty, is_discontinued)
VALUES
    ( 1, 'UltraBook Pro 14',                       2, 1299.00,  950.00,  15, FALSE),
    ( 2, 'Gaming Laptop X17',                      2, 1899.00, 1450.00,   6, FALSE),
    ( 3, 'Office Desktop Mini',                    2,  649.00,  470.00,   0, TRUE),
    ( 4, 'Galaxy Nova S',                          3,  899.00,  610.00,  40, FALSE),
    ( 5, 'Pixel Lite',                             3,  499.00,  330.00,  25, FALSE),
    ( 6, 'iPhone Classic 12',                      3,  699.00,  520.00,   0, TRUE),
    ( 7, 'Wireless Mouse',                         4,   25.00,    9.50, 300, FALSE),
    ( 8, 'Mechanical Keyboard',                    4,   89.00,   41.00, 120, FALSE),
    ( 9, 'USB-C Hub 7-in-1',                       4,   49.00,   18.00, 200, FALSE),
    (10, 'Noise Cancelling Headphones',            4,  249.00,  140.00,  60, FALSE),
    (11, 'Air Fryer 5L',                           6,  129.00,   72.00,  45, FALSE),
    (12, 'Robot Vacuum',                           6,  399.00,  260.00,  12, FALSE),
    (13, 'Espresso Machine',                       6,  549.00,  350.00,   8, FALSE),   -- never ordered
    (14, 'Chef Knife Set',                         5,   79.00,   30.00,  70, FALSE),
    (15, 'Non-Stick Pan',                          5,   35.00,   14.00, 150, FALSE),
    (16, 'SQL Performance Explained',              7,   39.00,   12.00,  90, FALSE),
    (17, 'Designing Data-Intensive Applications',  7,   45.00,   15.00,  80, FALSE),
    (18, 'The Pragmatic Programmer',               7,   42.00,   14.00,   0, FALSE),   -- out of stock, still sold
    (19, 'Smart Watch Fit',                     NULL,  199.00,  120.00,  35, FALSE),   -- uncategorised
    (20, 'Portable Projector',                     1,  329.00,  210.00,  10, FALSE);

INSERT INTO orders (order_id, customer_id, employee_id, order_date, status) VALUES
    ( 1,  1,    8, '2023-01-20 10:15:00', 'delivered'),
    ( 2,  2,    8, '2023-02-03 14:30:00', 'delivered'),
    ( 3,  3,    9, '2023-02-25 09:05:00', 'delivered'),
    ( 4,  1, NULL, '2023-03-14 19:45:00', 'delivered'),
    ( 5,  4,    9, '2023-04-02 11:20:00', 'cancelled'),
    ( 6,  5,   10, '2023-04-28 16:00:00', 'delivered'),
    ( 7,  6, NULL, '2023-05-15 08:30:00', 'returned'),
    ( 8,  7,    9, '2023-06-10 13:10:00', 'delivered'),
    ( 9,  3,    8, '2023-07-22 17:55:00', 'delivered'),
    (10,  8, NULL, '2023-08-05 12:00:00', 'delivered'),
    (11,  2,   10, '2023-09-18 10:40:00', 'delivered'),
    (12,  9,    8, '2023-10-30 15:25:00', 'delivered'),
    (13, 11,    9, '2023-11-24 09:00:00', 'delivered'),
    (14,  1,    8, '2023-12-15 18:20:00', 'delivered'),
    (15, 12, NULL, '2024-01-08 11:11:00', 'delivered'),
    (16,  5,   10, '2024-01-27 14:45:00', 'delivered'),
    (17, 13,   11, '2024-02-14 20:00:00', 'cancelled'),
    (18,  4, NULL, '2024-03-03 10:30:00', 'delivered'),
    (19, 14,    9, '2024-03-21 12:15:00', 'returned'),
    (20,  6,    8, '2024-04-09 16:40:00', 'delivered'),
    (21, 15, NULL, '2024-05-01 09:50:00', 'delivered'),
    (22,  3,    9, '2024-05-19 13:35:00', 'delivered'),
    (23, 16,   10, '2024-06-25 19:05:00', 'delivered'),
    (24,  7, NULL, '2024-07-30 08:15:00', 'shipped'),
    (25,  1,    8, '2024-08-18 15:00:00', 'shipped'),
    (26, 17,   11, '2024-09-02 11:45:00', 'pending'),
    (27, 10, NULL, '2024-10-10 17:30:00', 'shipped'),
    (28,  2,    8, '2024-11-29 10:00:00', 'pending'),
    (29, 11,    9, '2024-12-05 14:20:00', 'pending'),
    (30,  9, NULL, '2024-12-31 23:30:00', 'pending');   -- late on the last day of the year

INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount) VALUES
    ( 1,  1, 1, 1299.00, 0.00), ( 1,  7, 2,   25.00, 0.00),
    ( 2,  4, 1,  899.00, 0.10), ( 2, 10, 1,  249.00, 0.00),
    ( 3,  2, 1, 1899.00, 0.00), ( 3,  8, 1,   89.00, 0.00), ( 3,  7, 1,   25.00, 0.00),
    ( 4, 16, 2,   39.00, 0.00), ( 4, 17, 1,   45.00, 0.00),
    ( 5, 12, 1,  399.00, 0.00),
    ( 6,  5, 2,  499.00, 0.05), ( 6,  9, 2,   49.00, 0.00),
    ( 7, 11, 1,  129.00, 0.00),
    ( 8,  6, 1,  699.00, 0.00), ( 8, 10, 1,  249.00, 0.10),
    ( 9,  3, 1,  649.00, 0.00), ( 9,  7, 1,   25.00, 0.00),
    (10, 14, 1,   79.00, 0.00), (10, 15, 3,   35.00, 0.00),
    (11,  1, 1, 1249.00, 0.00), (11,  9, 1,   49.00, 0.00),   -- laptop sold at an older price
    (12,  4, 2,  899.00, 0.15),
    (13,  2, 1, 1799.00, 0.10), (13, 10, 2,  229.00, 0.00), (13,  8, 1,   79.00, 0.00),
    (14, 17, 3,   45.00, 0.00), (14, 18, 2,   42.00, 0.00), (14, 16, 1,   39.00, 0.00),
    (15, 11, 1,  129.00, 0.20), (15, 15, 2,   35.00, 0.00),
    (16, 12, 1,  399.00, 0.00),
    (17,  4, 1,  899.00, 0.00),
    (18,  1, 1, 1299.00, 0.05), (18,  9, 1,   49.00, 0.00), (18,  7, 1,   25.00, 0.00),
    (19,  5, 1,  499.00, 0.00),
    (20, 19, 1,  199.00, 0.00), (20, 10, 1,  249.00, 0.00),
    (21, 16, 1,   39.00, 0.00),
    (22,  8, 2,   89.00, 0.00), (22,  7, 2,   25.00, 0.00),
    (23, 11, 2,  129.00, 0.10), (23, 14, 1,   79.00, 0.00),
    (24, 20, 1,  329.00, 0.00), (24, 19, 1,  199.00, 0.05),
    (25,  2, 1, 1899.00, 0.05),
    (26, 17, 1,   45.00, 0.00), (26, 18, 1,   42.00, 0.00),
    (27,  4, 1,  899.00, 0.00),
    (28, 10, 1,  249.00, 0.20), (28, 12, 1,  399.00, 0.20),
    (29,  1, 2, 1299.00, 0.10),
    (30, 15, 4,   35.00, 0.00);

INSERT INTO payments (payment_id, order_id, amount, method, paid_at) VALUES
    ( 1,  1,  1349.00, 'card',       '2023-01-20 10:16:00'),
    ( 2,  2,  1058.10, 'upi',        '2023-02-03 14:31:00'),
    ( 3,  3,  1000.00, 'card',       '2023-02-25 09:06:00'),   -- split payment
    ( 4,  3,  1013.00, 'wallet',     '2023-02-25 09:07:00'),   -- split payment
    ( 5,  4,   123.00, 'netbanking', '2023-03-14 19:46:00'),
    ( 6,  6,  1046.10, 'card',       '2023-04-28 16:01:00'),
    ( 7,  7,   129.00, 'card',       '2023-05-15 08:31:00'),
    ( 8,  7,  -129.00, 'card',       '2023-05-29 10:00:00'),   -- refund
    ( 9,  8,   923.10, 'upi',        '2023-06-10 13:11:00'),
    (10,  9,   674.00, 'card',       '2023-07-22 17:56:00'),
    (11, 10,   184.00, 'cod',        '2023-08-09 15:00:00'),
    (12, 11,  1298.00, 'card',       '2023-09-18 10:41:00'),
    (13, 12,  1528.30, 'upi',        '2023-10-30 15:26:00'),
    (14, 13,  1500.00, 'card',       '2023-11-24 09:01:00'),   -- split payment
    (15, 13,   656.10, 'upi',        '2023-11-24 09:02:00'),   -- split payment
    (16, 14,   258.00, 'wallet',     '2023-12-15 18:21:00'),
    (17, 15,   173.20, 'card',       '2024-01-08 11:12:00'),
    (18, 16,   399.00, 'upi',        '2024-01-27 14:46:00'),
    (19, 18,  1308.05, 'card',       '2024-03-03 10:31:00'),
    (20, 19,   499.00, 'netbanking', '2024-03-21 12:16:00'),
    (21, 19,  -499.00, 'netbanking', '2024-04-02 09:00:00'),   -- refund
    (22, 20,   448.00, 'upi',        '2024-04-09 16:41:00'),
    (23, 21,    39.00, 'cod',        '2024-05-04 13:00:00'),
    (24, 22,   228.00, 'card',       '2024-05-19 13:36:00'),
    (25, 23,   311.20, 'upi',        '2024-06-25 19:06:00'),
    (26, 24,   518.05, 'card',       '2024-07-30 08:16:00'),
    (27, 25,  1804.05, 'card',       '2024-08-18 15:01:00'),
    (28, 27,   899.00, 'upi',        '2024-10-10 17:31:00'),
    (29, 29,  2338.20, 'card',       '2024-12-05 14:21:00');

-- The legacy export keeps every inconsistency the old system allowed (Week 05, Exercise 1).
INSERT INTO legacy_orders (order_ref, order_date, customer_email, customer_name, customer_city,
                           customer_phones, sales_rep, rep_office, product_sku, product_name,
                           category, unit_price, quantity) VALUES
    ('L-1001', '2022-01-15', 'ravi.k@example.com',  'Ravi Kumar',         'Pune',        '98200 11111; 98200 22222', 'Kiran', 'Delhi',     'SKU-101', 'Laptop Stand',        'Accessories', 49.00, 1),
    ('L-1001', '2022-01-15', 'ravi.k@example.com',  'Ravi Kumar',         'Pune',        '98200 11111; 98200 22222', 'Kiran', 'Delhi',     'SKU-104', 'USB-C Cable 1m',      'Cables',       9.00, 2),
    ('L-1002', '2022-02-03', 'priya.n@example.com', 'Priya Nair',         'Mumbai',      '98111 44444',              'Meena', 'Mumbai',    'SKU-105', 'Monitor 24in',        'Displays',   199.00, 1),
    ('L-1002', '2022-02-03', 'priya.n@example.com', 'Priya Nair',         'Mumbai',      '98111 44444',              'Meena', 'Mumbai',    'SKU-104', 'USB C Cable 1m',      'Cables',       9.00, 1),
    ('L-1003', '2022-03-10', 'sam.lee@example.com', 'Sam Lee',            'Singapore',   NULL,                       NULL,    NULL,        'SKU-102', 'Wireless Mouse',      'Accessories', 25.00, 2),
    ('L-1004', '2022-04-22', 'Ravi.K@example.com',  'Ravi Kumar',         'Pune',        '98200 11111',              'Kiran', 'New Delhi', 'SKU-103', 'Mechanical Keyboard', 'Peripherals', 89.00, 1),
    ('L-1005', '2022-05-05', 'anita.d@example.com', 'Anita Desai',        'Bengaluru',   '99000 33333',              'Meena', 'Mumbai',    'SKU-106', 'Webcam HD',           'Accessories', 59.00, 1),
    ('L-1005', '2022-05-06', 'anita.d@example.com', 'Anita Desai',        'Bengaluru',   '99000 33333',              'Meena', 'Mumbai',    'SKU-102', 'Wireless Mouse',      'Accessories', 22.50, 1),
    ('L-1006', '2022-06-18', 'priya.n@example.com', 'Priya Nair',         'Pune',        '98111 44444; 98111 55555', NULL,    NULL,        'SKU-103', 'Mechanical Keyboard', 'Accessories', 89.00, 1),
    ('L-1006', '2022-06-18', 'priya.n@example.com', 'Priya Nair',         'Pune',        '98111 44444; 98111 55555', NULL,    NULL,        'SKU-101', 'Laptop Stand',        'Accessories', 49.00, 1),
    ('L-1007', '2022-07-30', 'john.o@example.com',  'John O''Brien',      'London',      '+44 7700 900123',          NULL,    NULL,        'SKU-105', 'Monitor 24in',        'Displays',   189.00, 2),
    ('L-1008', '2022-08-12', 'anita.d@example.com', 'Anita Desai-Rao',    'Bengaluru',   '99000 33333',              'Kiran', 'Delhi',     'SKU-104', 'USB-C Cable 1m',      'Cables',       9.00, 3),
    ('L-1008', '2022-08-12', 'anita.d@example.com', 'Anita Desai-Rao',    'Bengaluru',   '99000 33333',              'Kiran', 'Delhi',     'SKU-102', 'Wireless Mouse',      'Accessories', 25.00, 1),
    ('L-1009', '2022-09-09', 'maria@example.com',   'Maria Garcia Lopez', 'Madrid',      NULL,                       NULL,    NULL,        'SKU-106', 'Webcam HD',           'Accessories', 59.00, 1),
    ('L-1010', '2022-10-01', 'cher@example.com',    'Cher',               'Los Angeles', '+1 310 555 0100',          'Meena', 'Mumbai',    'SKU-101', 'Laptop Stand',        'Accessories', 47.00, 2),
    ('L-1011', '2022-11-11', 'ravi.k@example.com',  'Ravi Kumar',         'Pune',        '98200 22222',              'Kiran', 'Delhi',     'SKU-102', 'Wireless Mouse',      'Accessories', 25.00, 1),
    ('L-1011', '2022-11-11', 'ravi.k@example.com',  'Ravi Kumar',         'Pune',        '98200 22222',              'Kiran', 'Delhi',     'SKU-106', 'Webcam HD',           'Accessories', 55.00, 1);
