/* INITIAL EDA */

-- See the first top 100 rows
SELECT * 
FROM bronze.nashville_housing
LIMIT 100;

-- Display all rows
SELECT * FROM bronze.nashville_housing;


/* STANDARDIZATION */

-- WARNING:
-- NEVER UPDATE ON THE RAW DATA.
-- Duplicate the raw dataset into a staging (or "Silver") process.

-- 💡 POSTGRES TRANSLATION:
-- CASE statements are ANSI SQL standard, so they work identically
-- in both PostgreSQL and SQL Server. No translation needed!
-- ⚠️ NOTE:
-- You have to include "END" for CASE to work.

BEGIN;
ROLLBACK;

DROP TABLE IF EXISTS silver.nashville_housing;

SAVEPOINT drop_table;
ROLLBACK TO SAVEPOINT drop_table;

/* DUPLICATE RAW DATA INTO STAGING (bronze–silver) */
CREATE TABLE silver.nashville_housing AS 
-- 💡 POSTGRES NOTE:
-- For some reason, PostgreSQL is case-sensitive and looks for lowercase by default.
-- To access SaleDate, I have to encapsulate it with double-quotes (") to act as an identifier.
-- Single-quote (') is used for text strings.
-- If possible (for the future), keep the columns lowercase and separated with underscores (_).
-- 💡 CTE NOTE:
-- They are defined by including "WITH" clause.
-- Their use-case is to make a chaotic SQL code into a beautifully structured, modular logic.
-- ℹ️ Don't try to cram all functions inside one CTE.
-- 🛑 Discovering that you can't DELETE FROM directly from a CTE.
WITH blank_to_nulls AS (
    SELECT 
        nullif(uniqueid_, '') AS unique_id,
        nullif(parcelid, '') AS parcel_id,
        nullif(landuse, '') AS land_use,
        nullif(propertyaddress, '') AS property_address,
        nullif(saledate, '') AS sale_date,
        nullif(saleprice, '') AS sale_price,
        nullif(legalreference, '') AS legal_reference,
        nullif(soldasvacant, '') AS sold_as_vacant,
        nullif(ownername, '') AS owner_name,
        nullif(owneraddress, '') AS owner_address,
        nullif(acreage, '') AS acre_age,
        nullif(taxdistrict, '') AS tax_district,
        nullif(landvalue, '') AS land_value,
        nullif(buildingvalue, '') AS building_value,
        nullif(totalvalue, '') AS total_value,
        nullif(yearbuilt, '') AS year_built,
        nullif(bedrooms, '') AS bedroom,
        nullif(fullbath, '') AS full_bathroom,
        nullif(halfbath, '') AS half_bathroom
    FROM bronze.nashville_housing
), 
standardized_records AS (
    SELECT 
        unique_id::int,
        parcel_id,
        land_use,
        regexp_replace(property_address, '\s+', ' ', 'g') AS property_address,
        sale_date::date,
        regexp_replace(sale_price, '[$,]', '', 'g')::NUMERIC AS sale_price,
        legal_reference,
        coalesce(regexp_like(sold_as_vacant, '^Y'), FALSE)::bool AS sold_as_vacant,
        owner_name,
        regexp_replace(owner_address, '\s+', ' ', 'g') AS owner_address,
        acre_age::NUMERIC,
        tax_district,
        land_value::NUMERIC,
        building_value::NUMERIC,
        total_value::NUMERIC,
        year_built::int,
        bedroom::int,
        full_bathroom::int,
        half_bathroom::int
    FROM blank_to_nulls
),
-- 💡 POSTGRES TRANSLATION:
-- position() is equivalent to charindex() on MySQL.
-- There's also strpos() but the order of operation is reversed.
-- And, char_length() and length() are equivalent to len() on MySQL.
-- Albeit, char_length() is more portable to other databases.
split_data AS (
    SELECT 
        unique_id,
        parcel_id,
        land_use,
        regexp_substr(property_address, '.+(?=,)') AS property_address,
        regexp_substr(property_address, '(?<=, ).+') AS property_city,
        EXTRACT(YEAR FROM sale_date) AS sale_year,
        EXTRACT(MONTH FROM sale_date) AS sale_month,
        EXTRACT(DAY FROM sale_date) AS sale_day,
        sale_price,
        legal_reference,
        sold_as_vacant,
        owner_name,
        (regexp_split_to_array(owner_address, ', '))[1] AS owner_address,
        (regexp_split_to_array(owner_address, ', '))[2] AS owner_city,
        (regexp_split_to_array(owner_address, ', '))[3] AS owner_state,
        -- 💡 POSTGRES TRANSLATION:
        -- There's not a 1-to-1 equivalent to PARSENAME() from Microsoft SQL Server to PostgreSQL.
        -- But, you can achieve the same results with SPLIT_PART().
        -- And, it's supposedly more powerful since it isn't restricted to the 4 parts or period delimiter (whatever that means)
        -- SPLIT_PART() takes three arguments: string, delimiter, and part_number.
        -- ⚠️ QUICK NOTE: PARSENAME() counts backward from right to left; SPLIT_PART() works from left to right.
        -- ℹ️ It helps to use TRIM() to remove any whitespace left behind.
        acre_age,
        tax_district,
        land_value,
        building_value,
        total_value,
        year_built,
        bedroom,
        full_bathroom,
        half_bathroom
    FROM standardized_records
)
SELECT * 
FROM split_data;

ALTER TABLE silver.nashville_housing
ADD PRIMARY KEY (unique_id);

SAVEPOINT create_silver_table;
ROLLBACK TO SAVEPOINT create_silver_table;


-- Identify missing address records

-- 💡 LOGIC NOTE:
-- Rows with the same "parcel_id" usually have the same "property_address".

SELECT *
FROM silver.nashville_housing
WHERE property_address IS NULL
ORDER BY unique_id;

-- Check parcel_id to find missing addresses

-- Identify "parcel_id" with different address.
-- "parcel_id" must have the same address.
-- Preview self-join lookup using coalesce()

SELECT 
    nh0.unique_id,
    nh1.unique_id,
    nh0.property_address,
    nh0.property_city,
    nh1.property_address,
    nh1.property_city,
    coalesce(nh0.property_address, nh1.property_address),
    coalesce(nh0.property_city, nh1.property_city)
FROM silver.nashville_housing AS nh0
INNER JOIN silver.nashville_housing AS nh1
    ON nh0.parcel_id = nh1.parcel_id
    AND nh0.unique_id <> nh1.unique_id
    AND nh0.property_address IS NULL
    AND nh0.property_city IS NULL
ORDER BY 1;

-- 💡 POSTGRES TRANSLATION:
-- coalesce() is the equivalent to ISNULL() from Microsoft SQL Server, 
-- but far stronger since it can accept multiple NULL values. 
-- ISNULL() is limited to a single fallback, whereas coalesce() can handle multiple.

-- Populate property_addresses
UPDATE silver.nashville_housing AS nh0
SET 
    property_address = coalesce(nh0.property_address, nh1.property_address),
    property_city = coalesce(nh0.property_city, nh1.property_city)
FROM silver.nashville_housing AS nh1
WHERE nh0.parcel_id = nh1.parcel_id
    AND nh0.unique_id <> nh1.unique_id
    AND nh0.property_address IS NULL
    AND nh0.property_city IS NULL;

SAVEPOINT populate_property;
ROLLBACK TO SAVEPOINT populate_property;


/* REMOVE DUPLICATES */

-- ⚠️ NOTE:
-- For the purpose of this project, we will be removing duplicates.
-- In the future, it is NOT best practice to remove any sort of data
-- in a database.

-- Test CTE, ROW_NUMBER, OVER, and PARTITION BY (Part 1)
WITH filtered_properties AS (
    SELECT 
        *,
        ROW_NUMBER() OVER (
            PARTITION BY 
                parcel_id,
                property_address,
                property_city,
                sale_price,
                sale_year,
                sale_month,
                sale_day,
                legal_reference
            ORDER BY unique_id
        ) AS times_row_counted
    FROM silver.nashville_housing
),
aggregated_row AS (
    SELECT * 
    FROM filtered_properties
    WHERE times_row_counted > 1
    ORDER BY parcel_id
)
SELECT * 
FROM aggregated_row;
    

-- Test CTE, ROW_NUMBER, OVER, and PARTITION BY (Part 2)
WITH duplicate_finder_cte AS (
    SELECT 
        unique_id,
        ROW_NUMBER() OVER (
            PARTITION BY 
                parcel_id,
                property_address,
                property_city,
                sale_price,
                sale_year,
                sale_month,
                sale_day,
                legal_reference
            ORDER BY unique_id
        ) AS times_row_counted
    FROM silver.nashville_housing
)
SELECT *
FROM silver.nashville_housing
WHERE unique_id IN (
    SELECT unique_id
    FROM duplicate_finder_cte
    WHERE times_row_counted > 1
);


-- Delete duplicates

-- 💡 SAFETY NOTE:
-- 1. You can't directly DELETE or UPDATE command on a CTE.
--    Instead, use CTE to isolate unique keys ("UniqueID "), then
--    DELETE FROM the main table WHERE the key matches the duplication.
-- 2. Use "UniqueID " inside of CTE to optimize speed.

WITH duplicate_finder_cte AS (
    SELECT 
        unique_id,
        ROW_NUMBER() OVER (
            PARTITION BY 
                parcel_id, 
                property_address,
                property_city,
                sale_price, 
                sale_year, 
                sale_month, 
                sale_day, 
                legal_reference
            ORDER BY unique_id
        ) AS times_row_counted
    FROM silver.nashville_housing
)
DELETE 
FROM silver.nashville_housing
WHERE unique_id IN (
    SELECT unique_id
    FROM duplicate_finder_cte
    WHERE times_row_counted > 1
);

SAVEPOINT drop_duplicates;
ROLLBACK TO SAVEPOINT drop_duplicates;


/* DELETE UNUSED COLUMNS */

-- 💡 SAFETY NOTE:
-- Best practices is to never delete columns inside of your raw data.
-- 1. It destroys data provenance ("Paper Trail")
-- 2. Breaks downstream applications
-- 3. Postgres is "fake" dropping by making it "invisible": you don't reclaim
--    the space on the hard drive.
-- If you need to do it, please contact the person responsible for the data.
-- ℹ️ Only do it if you created a custom view that's not supposed to be there.

ALTER TABLE silver.nashville_housing 
    DROP COLUMN tax_district;

SAVEPOINT unused_columns;
ROLLBACK TO SAVEPOINT unused_columns;

COMMIT;


/* ================================================================
   💡 PORTFOLIO NOTE:
   Do not include DROP COLUMN in the final file.
   "To maintain data provenance and preserve the raw source lineage, 
   the original unparsed columns were left intact in the base table. 
   Instead, a downstream production view (silver.nashville_housing) 
   was created to expose only the standardized, split, and verified 
   data fields for reporting tools."
   ================================================================ */


SELECT * FROM bronze.nashville_housing;
SELECT * FROM silver.nashville_housing;


-- What's the average sale price per land use in Nashville per year?

BEGIN;
ROLLBACK;

DROP TABLE IF EXISTS gold.nashville_housing_average_sale_price_per_land_use;
SAVEPOINT drop_table;

CREATE TABLE gold.nashville_housing_average_sale_price_per_land_use AS
WITH housing_detail AS (
    SELECT 
        land_use, 
        sale_year, 
        sale_month, 
        sale_day, 
        sale_price, 
        sold_as_vacant, 
        acre_age, 
        land_value, 
        building_value, 
        total_value, 
        year_built, 
        bedroom, 
        full_bathroom, 
        half_bathroom
    FROM silver.nashville_housing
    WHERE property_city = 'NASHVILLE'
)
SELECT sale_year, land_use, AVG(sale_price)::NUMERIC(20, -2) average_sale_price 
FROM housing_detail
GROUP BY sale_year, land_use
ORDER BY sale_year, land_use;

COMMIT;

SELECT * FROM gold.nashville_housing_average_sale_price_per_land_use;


-- What are the total of units for each land categories?

BEGIN;
ROLLBACK;

DROP TABLE IF EXISTS gold.nashville_housing_total_units_per_land_use;
SAVEPOINT drop_table;
ROLLBACK TO SAVEPOINT drop_table;

CREATE TABLE gold.nashville_housing_total_units_per_land_use AS
WITH city_nashville AS (
    SELECT *
    FROM silver.nashville_housing
    WHERE property_city = 'NASHVILLE'
)
SELECT land_use, count(*) AS total_unit
FROM silver.nashville_housing
GROUP BY land_use
ORDER BY land_use;

COMMIT;

SELECT * FROM gold.nashville_housing_total_units_per_land_use;
