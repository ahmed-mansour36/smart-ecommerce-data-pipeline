
select * from [dbo].[customers]
select * from [dbo].[addresses]

select * from [dbo].[products]
select * from [dbo].[categories]

select * from [dbo].[reviews]

select * from [dbo].[cart]

select * from [dbo].[cart_items]

select * from [dbo].[orders]

select * from [dbo].[order_items]

select * from [dbo].[shipping]

select * from [dbo].[payments]



--fact_order_items
order_item_id
order_id
customer_id
shipping_id
product_id
order_date_key
shipping_date_key
delivery_date_key
payment_date_key
payment_method
unit_price
item_total_price
item_quantity
order_status_id
payment_status_id
shipping_status_id
tracking_number




select distinct carrier from shipping
select count(distinct tracking_number) from shipping
select count( tracking_number) from shipping

select count( tracking_number) from shipping



payment_method
Cash_on_Delivery
Credit_Card
PayPal

paid
pending
failed
refunded

select distinct payment_method from payments
select distinct status from shipping
pending
delivered
cancelled
shipped
select distinct status from payments
paid
pending
failed
refunded
select distinct status from orders
pending
delivered
cancelled
shipped

select distinct payment_method from payments

--------------------------------------------------------------------------------------------------------------------------------

-- 1. Create the dimension table if it does not exist
IF NOT EXISTS (SELECT * FROM sysobjects WHERE name='dim_calendar' AND xtype='U')
CREATE TABLE dim_calendar (
    DateKey INT NOT NULL PRIMARY KEY, -- Surrogate Key for joining
    FullDate DATE NOT NULL,           -- Natural Key
    DayNumberOfWeek TINYINT NOT NULL,
    DayName NVARCHAR(10) NOT NULL,
    DayNumberOfMonth TINYINT NOT NULL,
    DayNumberOfYear SMALLINT NOT NULL,
    WeekNumberOfYear TINYINT NOT NULL,
    MonthNumber TINYINT NOT NULL,
    MonthName NVARCHAR(10) NOT NULL,
    QuarterNumber TINYINT NOT NULL,
    QuarterName NVARCHAR(6) NOT NULL,
    YearNumber INT NOT NULL,
    IsWeekend BIT NOT NULL
);
GO

-- 2. Declare variables to hold the start and end date for the population
DECLARE @StartDate DATE = '2000-01-01';
DECLARE @EndDate DATE = '2050-12-31';

-- 3. Use a recursive CTE to generate a sequence of dates
WITH DateSequence AS (
    SELECT @StartDate AS FullDate
    UNION ALL
    SELECT DATEADD(DAY, 1, FullDate)
    FROM DateSequence
    WHERE FullDate < @EndDate
)

-- 4. Insert the generated dates and their calculated attributes into the table
INSERT INTO dim_calendar (
    DateKey,        -- This is the Integer Surrogate Key (yyyyMMdd)
    FullDate,       -- This is the actual DATE
    DayNumberOfWeek,
    DayName,
    DayNumberOfMonth,
    DayNumberOfYear,
    WeekNumberOfYear,
    MonthNumber,
    MonthName,
    QuarterNumber,
    QuarterName,
    YearNumber,
    IsWeekend
)
SELECT
    -- *** THE CRITICAL LINE FOR JOINING ***
    -- Convert the date to an integer in the format yyyyMMdd.
    -- This becomes the Surrogate Key (DateKey) for joins.
    CONVERT(INT, CONVERT(CHAR(8), ds.FullDate, 112)) AS DateKey,

    ds.FullDate, -- The natural date, useful for BETWEEN queries in reports.
    ((DATEPART(WEEKDAY, ds.FullDate) + @@DATEFIRST + 5) % 7) + 1 AS DayNumberOfWeek,
    DATENAME(WEEKDAY, ds.FullDate) AS DayName,
    DATEPART(DAY, ds.FullDate) AS DayNumberOfMonth,
    DATEPART(DAYOFYEAR, ds.FullDate) AS DayNumberOfYear,
    DATEPART(ISO_WEEK, ds.FullDate) AS WeekNumberOfYear,
    DATEPART(MONTH, ds.FullDate) AS MonthNumber,
    DATENAME(MONTH, ds.FullDate) AS MonthName,
    DATEPART(QUARTER, ds.FullDate) AS QuarterNumber,
    CONCAT('Q', DATEPART(QUARTER, ds.FullDate)) AS QuarterName,
    DATEPART(YEAR, ds.FullDate) AS YearNumber,
    CASE WHEN ((DATEPART(WEEKDAY, ds.FullDate) + @@DATEFIRST + 5) % 7) + 1 IN (6, 7) THEN 1 ELSE 0 END AS IsWeekend
FROM
    DateSequence ds
OPTION (MAXRECURSION 0);

-- 5. Create indexes. The primary key on DateKey is already created.
-- Add an index on FullDate for queries that use the date itself.
CREATE INDEX IX_dim_calendar_FullDate ON dim_calendar(FullDate);

-- 6. Select a sample to verify the DateKey is correct
SELECT TOP 10
    DateKey,
    FullDate,
    YearNumber,
    QuarterName,
    MonthName,
    DayName
FROM dim_calendar
ORDER BY FullDate;

--------------------------------------------------------------------------------------------------------------------------------

--dim_status
CREATE TABLE dim_status (
    status_id INT,
    entity_type VARCHAR(50),   -- order / payment / shipping
    status_code VARCHAR(50),   -- pending, delivered, paid, etc.
    description VARCHAR(255)
);

--dim_status
    status_id 
    entity_type -- order / payment / shipping
    status_code -- pending, delivered, paid, etc.
    description 


-- Orders
INSERT INTO dim_status VALUES (1, 'order', 'pending', 'Order created and awaiting processing');
INSERT INTO dim_status VALUES (2, 'order', 'shipped', 'Order has been shipped');
INSERT INTO dim_status VALUES (3, 'order', 'delivered', 'Order delivered successfully');
INSERT INTO dim_status VALUES (4, 'order', 'cancelled', 'Order was cancelled');

-- Shipping
INSERT INTO dim_status VALUES (5, 'shipping', 'pending', 'Shipment not yet dispatched');
INSERT INTO dim_status VALUES (6, 'shipping', 'shipped', 'Shipment left warehouse');
INSERT INTO dim_status VALUES (7, 'shipping', 'delivered', 'Shipment delivered to customer');
INSERT INTO dim_status VALUES (8, 'shipping', 'cancelled', 'Shipment cancelled');

-- Payments
INSERT INTO dim_status VALUES (9, 'payment', 'pending', 'Payment initiated but not completed');
INSERT INTO dim_status VALUES (10, 'payment', 'paid', 'Payment completed successfully');
INSERT INTO dim_status VALUES (11, 'payment', 'failed', 'Payment attempt failed');
INSERT INTO dim_status VALUES (12, 'payment', 'refunded', 'Payment refunded to customer');

--------------------------------------------------------------------------------------------------------------------------------

--dim_shipping
shipping_sk
shipping_id
carrier
tracking_number
shipping_status

--dim_payments
payment_sk
payment_id
payment_method
payment_status


--------------------------------------------------------------------------------------------------------------------------------

--dim_customers
customer_sk
customer_id
first_name
last_name
phone_number
gender
birth_date
join_date
street
city
state
country
zip_code
address_type
address_effective_date_key
address_termination_date_key
is_active

--------------------------------------------------------------------------------------------------------------------------------

--dim_products
	product_sk
	product_id
	product_name
	description
	category_id
	category_name
	brand
	price_start_date_key
	price_end_date_key
	price_is_active
	product_date_key

--------------------------------------------------------------------------------------------------------------------------------

--fact_inventory
product_sk
inventory_date_key
stock_quantity

--------------------------------------------------------------------------------------------------------------------------------

--fact_order_lines 
    order_line_id      
    order_id          
    customer_address_sk       
    shipping_sk
    product_sk
	payment_sk
    order_date_key     
    shipping_date_key  
    delivery_date_key  
    payment_date_key   
    unit_price        
    item_quantity      
    line_total_price  
    order_status    

	--------------------------------------------------------------------------------------------------------------------------------

	--fact_reviews
	review_id 
	product_sk
	customer_sk
	review_date_key
	rating
	comment
	
	--------------------------------------------------------------------------------------------------------------------------------

	--fact_cart_lines
	cart_item_id
    cart_id
	order_id
    customer_sk
    product_sk
    cart_date_key
    quantity
	is_converted_to_order