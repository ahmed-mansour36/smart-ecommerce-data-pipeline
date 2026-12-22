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
DECLARE @StartDate DATE = '1900-01-01';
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


--dim_shipping
shipping_sk
shipping_id
carrier
tracking_number
shipping_status

	--------------------------------------------------------------------------------------------------------------------------------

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
    customer_sk       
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


	-- =======================
-- DIMENSIONS
-- =======================
drop table dim_shipping
CREATE TABLE dim_shipping (
    shipping_sk INT,
    shipping_id INT not null,
    carrier NVARCHAR(50) not null,
    tracking_number NVARCHAR(50) not null,
    shipping_status NVARCHAR(50)not null,
	entry_date_key INT
);
SELECT COUNT(*) AS cnt FROM dim_customers;


------------------------------------------------------------------
drop table dim_payments

CREATE TABLE dim_payments (
    payment_sk INT,
    payment_id INT not null,
    payment_method NVARCHAR(50),
    payment_status NVARCHAR(50),
	entry_date_key INT
);

------------------------------------------------------------------

drop table dim_customers
CREATE TABLE dim_customers (
    customer_sk INT not null,
    customer_id INT,
    first_name NVARCHAR(50),
    last_name NVARCHAR(50),
	email NVARCHAR(50),
    phone_number NVARCHAR(50),
    gender NVARCHAR(50),
    birth_date_key INT,
    join_date_key INT,
	address_id INT not null,
    street NVARCHAR(50),
    city NVARCHAR(50),
    state NVARCHAR(50),
    country NVARCHAR(50),
    zip_code VARCHAR(50),
    address_effective_date_key date,
    address_termination_date_key date,
    is_active int,
	entry_date_key INT
);
dim_customers
------------------------------------------------------------------
drop TABLE dim_products
CREATE TABLE dim_products (
    product_sk INT,
    product_id INT,
    product_name NVARCHAR(50),
    description NVARCHAR(MAX),
    category_id INT,
    category_name NVARCHAR(50),
    brand NVARCHAR(50),
	price FLOAT,
    price_start_date_key date,
    price_end_date_key date,
    price_is_active int,
    product_date_key INT,
	entry_date_key INT
);

-- =======================
-- FACTS
-- =======================

SELECT 
  dp.product_sk,
  COALESCE(ps.stock_quantity,0) - COALESCE(s.sold_qty,0) AS stock_quantity
FROM [final_project_DEPI_dwh].[dbo].[dim_products] as dp
LEFT JOIN products ps ON dp.product_id = ps.product_id
LEFT JOIN (
    SELECT product_sk, SUM(item_quantity) AS sold_qty
    FROM [final_project_DEPI_dwh].[dbo].[fact_order_lines]
    GROUP BY product_sk
) s ON dp.product_sk = s.product_sk;

SELECT product_id, stock_quantity FROM products;

SELECT product_sk, product_id FROM [final_project_DEPI_dwh].[dbo].[dim_products];
SELECT TOP 100 product_sk, item_quantity FROM [final_project_DEPI_dwh].[dbo].[fact_order_lines];


select * from [final_project_DEPI_dwh].[dbo].[fact_inventory]
select * from [dbo].[products]
select top 100 * from [final_project_DEPI_dwh].[dbo].[fact_order_lines]
CREATE TABLE fact_inventory (
    product_sk INT,
    inventory_date_key INT,
    stock_quantity INT,
);

------------------------------------------------------------------

CREATE TABLE fact_order_lines (
    order_line_id INT,
    order_id INT,
    customer_sk INT,
    shipping_sk INT,
    product_sk INT,
    payment_sk INT,
    order_date_key INT,
    shipping_date_key INT,
    delivery_date_key INT,
    payment_date_key INT,
    unit_price FLOAT,
    item_quantity INT,
    line_total_price FLOAT,
    order_status NVARCHAR(50),
);
select * from [dbo].[orders] 
select * from [dbo].[order_items]
------------------------------------------------------------------
select r.*
FROM  reviews r
JOIN customers c ON r.customer_id = c.customer_id
JOIN products p ON r.product_id = p.product_id

select * from reviews

select * from [final_project_DEPI_dwh].[dbo].[fact_reviews]

CREATE TABLE fact_reviews (
    review_id INT,
    product_sk INT,
    customer_sk INT,
    rating TINYINT,
    comment NVARCHAR(MAX),
	review_date_key INT
);

------------------------------------------------------------------

select ci.[cart_item_id],c.[cart_id],o.[order_id],c.[customer_id],ci.[product_id],c.[created_at],ci.[quantity]
from [dbo].[cart_items] as ci
inner join [dbo].[cart] as c
on c.[cart_id] = ci.[cart_id]
inner join [dbo].[orders] o
on o.[customer_id] = c.[customer_id]

select * from [final_project_DEPI].[dbo].[cart_items] where cart_id = 4570
select * from fact_cart_lines  where cart_id = 4570
CREATE TABLE fact_cart_lines (
    cart_item_id INT PRIMARY KEY,
    cart_id BIGINT,
    customer_sk INT,
    product_sk INT,
    cart_date_key INT,
    quantity BIGINT,
    --is_converted_to_order BIT,
);
select * from [dbo].[cart_items]

-----------------------------------------------------------------------------------------------dim_customers
SELECT 
    c.customer_id,
    c.first_name,
    c.last_name,
    c.email,
    c.phone_number,
    c.gender,
    c.[birth_date],
    c.[join_date],
    a.address_id,
    a.street,
    a.city,
    a.state,
    a.country,
    a.zip_code,
    a.type
    FROM customers c
    INNER JOIN addresses a
    ON a.customer_id = c.customer_id
	where c.customer_id = 5

	select * from [dbo].[addresses] where customer_id = 5

------------------------------------------------------------------------------------------dim_products
select p.[product_id],p.[product_name],p.[description],p.[category_id],c.[category_name],
p.[brand],p.[price_usd],p.[created_at]
from [dbo].[products] p
inner join [dbo].[categories] c
on c.[category_id] = p.[category_id]
where product_id between 1 and 5
SELECT 
    p.[product_id],
    p.[product_name],
    p.[description],
    p.[category_id],
    c.[category_name],
    p.[brand],
    p.[price_usd],
    p.[created_at]
FROM [dbo].[products] p
INNER JOIN [dbo].[categories] c
    ON c.[category_id] = p.[category_id];


------------------------------------------------------------------------------------------dim_shipping
select [shipping_id],
       [carrier],
       [tracking_number],
       [status]
from [dbo].[shipping]

------------------------------------------------------------------fact_order_lines
select
oi.[order_item_id],
o.[order_id],o.customer_id,oi.product_id,o.payment_id,o.shipping_id,o.[order_date],
s.[shipping_date],s.[delivery_date],
p.[payment_date],
oi.[unit_price],oi.[quantity],(oi.unit_price * oi.quantity) AS line_total_price,
o.[status]
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
JOIN shipping s ON o.shipping_id = s.shipping_id
JOIN payments p ON o.payment_id = p.payment_id

------------------------------------------------------------------fact_reviews
select r.*
FROM  reviews r
JOIN customers c ON r.customer_id = c.customer_id
JOIN products p ON r.product_id = p.product_id

------------------------------------------------------------------------------------------
select [customer_sk],[customer_id] from [final_project_DEPI_dwh].[dbo].[dim_customers] 
select [payment_sk],[payment_id] from [final_project_DEPI_dwh].[dbo].[dim_payments]
select [shipping_sk],[shipping_id] from [final_project_DEPI_dwh].[dbo].[dim_shipping]
select [product_sk],[product_id] from [final_project_DEPI_dwh].[dbo].[dim_products]

sp_help dim_products;

SELECT customer_id, COUNT(*) as cnt
FROM [dbo].[addresses]
GROUP BY customer_id
HAVING COUNT(*) > 2;

------------------------------------------------------------------------------------------

select * from [dbo].[dim_payments]
select * from [dbo].[dim_products]
select * from [dbo].[dim_shipping]
select * from [dbo].[dim_customers]
select * from [final_project_DEPI].[dbo].[addresses]




select * from [dbo].[addresses] 

BEGIN TRANSACTION;
UPDATE addresses
SET street   = 'New Street 456',
    city     = 'New City',
    state    = 'New State',
    country  = 'New Country',
    zip_code = '123456'
--    type     = 'billing'
WHERE customer_id = 4 and type = 'shipping';


select * from [dbo].[addresses] 
BEGIN TRANSACTION;
INSERT INTO addresses (address_id, customer_id, street, city, state, country, zip_code, type)
VALUES (13539,5, 'New Street 678', 'New City', 'New State', 'New Country', '1234567', 'billing');
select * from [dbo].[addresses] where customer_id = 5

commit

DELETE FROM addresses
WHERE address_id = 13539;