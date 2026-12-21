
/*
===============================================================================
Olist | BRONZE.SELLERS — DATA PROFILING
===============================================================================

Purpose
-------
Profile the raw seller table before building the Silver layer.

Source table
------------
bronze.sellers

Checks
------
1. Seller ID completeness, uniqueness, format and referential integrity.
2. Postal-code prefix completeness, format and distribution.
3. City completeness, normalisation and suspicious values.
4. State completeness, format, validity and distribution.
5. Cross-column consistency between postal prefix, city and state,
   including a comparison with the customers table.

Notes
-----
- This script is read-only against Bronze, except for enabling the unaccent
  extension if it is not already installed.
- Do not update or correct Bronze values during profiling.
- Unusual values are identified for review; they are not automatically errors.
- Results are recorded as "-- Result:" comments under each query.
===============================================================================
*/

-- Required for accent-insensitive city comparisons.
CREATE EXTENSION IF NOT EXISTS unaccent;


-- ============================================================================
-- 1. TABLE OVERVIEW
-- ============================================================================

SELECT
    COUNT(*) AS total_rows
FROM bronze.sellers;
-- Result: 3,095


-- ============================================================================
-- 2. SELLER_ID
-- Expected: non-null, non-empty, unique, 32 lowercase alphanumeric characters.
-- ============================================================================

-- 2.1 Missing values and surrounding spaces
SELECT
    COUNT(*) FILTER (WHERE seller_id IS NULL) AS null_rows,
    COUNT(*) FILTER (WHERE seller_id = '') AS empty_rows,
    COUNT(*) FILTER (WHERE seller_id <> TRIM(seller_id)) AS padded_rows
FROM bronze.sellers;
-- Result: 0 / 0 / 0

-- 2.2 Row count versus distinct IDs
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT seller_id) AS distinct_ids
FROM bronze.sellers;
-- Result: 3,095 / 3,095 (seller_id is unique)

-- 2.3 ID length distribution
SELECT
    LENGTH(seller_id) AS id_length,
    COUNT(*) AS row_count
FROM bronze.sellers
GROUP BY LENGTH(seller_id)
ORDER BY id_length;
-- Result: 32 -> 3,095 (one length for every row)

-- 2.4 IDs that do not contain only lowercase letters and digits
SELECT
    COUNT(*) AS invalid_format_rows
FROM bronze.sellers
WHERE seller_id !~ '^[a-z0-9]+$';
-- Result: 0

-- 2.5 Order items whose seller ID has no matching seller
SELECT
    COUNT(*) AS orphan_order_item_rows
FROM bronze.order_items AS oi
LEFT JOIN bronze.sellers AS s
    ON s.seller_id = oi.seller_id
WHERE s.seller_id IS NULL;
-- Result: 0

-- 2.6 Sellers that are not referenced by any order item
SELECT
    COUNT(*) AS sellers_without_items
FROM bronze.sellers AS s
LEFT JOIN bronze.order_items AS oi
    ON oi.seller_id = s.seller_id
WHERE oi.seller_id IS NULL;
-- Result: 0 (every seller has at least one item)


-- ============================================================================
-- 3. SELLER_ZIP_CODE_PREFIX
-- Expected: non-null, non-empty, five digits. Keep as TEXT to preserve zeros.
-- ============================================================================

-- 3.1 Completeness, padding and length
SELECT
    COUNT(*) FILTER (
        WHERE seller_zip_code_prefix IS NULL
    ) AS null_rows,
    COUNT(*) FILTER (
        WHERE seller_zip_code_prefix = ''
    ) AS empty_rows,
    COUNT(*) FILTER (
        WHERE seller_zip_code_prefix <> TRIM(seller_zip_code_prefix)
    ) AS padded_rows,
    MIN(LENGTH(seller_zip_code_prefix)) AS min_length,
    MAX(LENGTH(seller_zip_code_prefix)) AS max_length
FROM bronze.sellers;
-- Result: 0 / 0 / 0 / 5 / 5

-- 3.2 Postal prefixes that are not exactly five digits
SELECT
    COUNT(*) AS invalid_zip_prefix_rows
FROM bronze.sellers
WHERE seller_zip_code_prefix !~ '^[0-9]{5}$';
-- Result: 0

-- 3.3 Number of distinct postal prefixes
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT seller_zip_code_prefix) AS distinct_zip_prefixes
FROM bronze.sellers;
-- Result: 3,095 / 2,246

-- 3.4 Rows whose postal prefix starts with zero
SELECT
    COUNT(*) AS leading_zero_rows
FROM bronze.sellers
WHERE seller_zip_code_prefix LIKE '0%';
-- Result: 1,027 (leading zeros are preserved; keep the column as TEXT)

-- 3.5 Postal prefixes shared by multiple sellers
SELECT
    COUNT(*) AS prefixes_used_by_multiple_sellers
FROM (
    SELECT seller_zip_code_prefix
    FROM bronze.sellers
    GROUP BY seller_zip_code_prefix
    HAVING COUNT(*) > 1
) AS repeated_prefixes;
-- Result: 537

-- 3.6 Most frequently used postal prefixes (top 10)
SELECT
    seller_zip_code_prefix,
    COUNT(*) AS seller_count
FROM bronze.sellers
GROUP BY seller_zip_code_prefix
HAVING COUNT(*) > 1
ORDER BY seller_count DESC, seller_zip_code_prefix
LIMIT 10;
-- Result: 14940 is the most used prefix with 49 sellers

-- 3.7 Sellers using prefix 14940 (all Ibitinga)
SELECT
    seller_zip_code_prefix,
    seller_city,
    COUNT(*) AS seller_count
FROM bronze.sellers
WHERE seller_city = 'ibitinga'
GROUP BY seller_zip_code_prefix, seller_city
ORDER BY seller_count DESC;
-- Result: 14940 / ibitinga / 49 (the only prefix used by Ibitinga sellers)
-- Hypothesis: Ibitinga is a textile-production hub. Not provable from this data.


-- ============================================================================
-- 4. SELLER_CITY
-- Expected: populated and trimmed. Values may need standardisation or review.
-- ============================================================================

-- 4.1 Completeness and surrounding spaces
SELECT
    COUNT(*) FILTER (WHERE seller_city IS NULL) AS null_rows,
    COUNT(*) FILTER (WHERE seller_city = '') AS empty_rows,
    COUNT(*) FILTER (
        WHERE seller_city <> TRIM(seller_city)
    ) AS padded_rows
FROM bronze.sellers;
-- Result: 0 / 0 / 0

-- 4.2 Distinct city counts before and after normalisation
SELECT
    COUNT(DISTINCT seller_city) AS distinct_raw,
    COUNT(DISTINCT LOWER(TRIM(seller_city))) AS distinct_lowercase,
    COUNT(
        DISTINCT UNACCENT(LOWER(TRIM(seller_city)))
    ) AS distinct_unaccented
FROM bronze.sellers;
-- Result: 611 / 611 / 610 (only the accent changes the count)

-- 4.3 City values that are not lowercase
SELECT
    COUNT(*) AS non_lowercase_rows
FROM bronze.sellers
WHERE seller_city <> LOWER(seller_city);
-- Result: 0

-- 4.4 City values containing characters or patterns that need review
-- This catches punctuation, digits, email-like values and formatting variants.
SELECT
    seller_city,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_city ~ '[/,\\()@´0-9]'
GROUP BY seller_city
ORDER BY row_count DESC, seller_city;
-- Result: 23 rows in total. Examples: "auriflama/sp", "pinhais/pr",
--   "novo hamburgo, rio grande do sul, brasil", "rio de janeiro \rio de janeiro",
--   "santa barbara d´oeste" (2 rows), "04482255" (a number),
--   "vendas@creditparts.com.br" (an email address)

-- 4.5 City values containing a state abbreviation as a separate token
-- (exploratory; superseded by 4.6, which uses the final rule)
SELECT
    seller_city,
    seller_state,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_city ~
    '(^|[^a-z])(sp|pr|mg|sc|rj|rs|es|go|df)($|[^a-z])'
GROUP BY seller_city, seller_state
ORDER BY row_count DESC, seller_city;
-- Result: 15 distinct values, 20 rows. Examples: "sp" (4), "sao paulo - sp" (3),
--   "lages - sc", "brasilia df", "aguas claras df" (state column says SP)

-- 4.6 Final rule: combined count of suspicious city rows.
-- This is the same rule used for is_city_suspicious in Silver.
-- OR ensures a row matching both rules is counted only once.
SELECT
    COUNT(*) AS suspicious_city_rows
	
FROM bronze.sellers
WHERE seller_city ~ '[/,\\()@´0-9]'
   OR seller_city ~
      '(^|[ /-])(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|sc|sp|se|to)$';
-- Result: 36 (about 1.16% of 3,095 rows)


SELECT couCASE
			WHEN
				
	
FROM bronze.customers


-- 4.6a Check the final rule from the other direction: rows that the old
-- state-code pattern found but the final rule does not catch.
SELECT
    seller_city,
    seller_state,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_city ~ '(^|[^a-z])(sp|pr|mg|sc|rj|rs|es|go|df)($|[^a-z])'
  AND NOT (
        seller_city ~ '[/,\\()@´0-9]'
     OR seller_city ~ '(^|[ /-])(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|sc|sp|se|to)$'
  )
GROUP BY seller_city, seller_state;
-- Result: 0 rows (the final rule misses nothing the old pattern found)

-- 4.6b List what the final rule flags (30 distinct values, 36 rows).
-- Used to confirm that no ordinary city name is caught.
SELECT
    seller_city,
    seller_state,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_city ~ '[/,\\()@´0-9]'
   OR seller_city ~
      '(^|[ /-])(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|sc|sp|se|to)$'
GROUP BY seller_city, seller_state
ORDER BY seller_city;
-- Result: only typed-in formats (slash, comma, backslash, hyphen, state code
--   at the end, email, number, wrong apostrophe). No ordinary city names.
--   Borderline: "arraial d'ajuda (porto seguro)" is a real place with a
--   formatting variant.

-- 4.7 City values that do not start with a lowercase letter
SELECT
    seller_city,
    seller_state,
    seller_zip_code_prefix
FROM bronze.sellers
WHERE seller_city !~ '^[a-z]';
-- Result: 1 row: "04482255" / RJ / 22790

-- 4.8 Accented city values (explains 611 -> 610 in 4.2)
SELECT
    seller_city,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_city <> UNACCENT(seller_city)
GROUP BY seller_city;
-- Result: "são paulo" (1 row). Customers use "sao paulo" without the accent.

-- 4.9 Postal prefixes associated with more than one city
SELECT
    seller_zip_code_prefix,
    COUNT(DISTINCT seller_city) AS distinct_cities
FROM bronze.sellers
GROUP BY seller_zip_code_prefix
HAVING COUNT(DISTINCT seller_city) > 1
ORDER BY distinct_cities DESC, seller_zip_code_prefix;
-- Result: 34 prefixes, each with 2 cities

-- 4.10 Inspect selected postal prefixes with multiple city values
SELECT
    seller_zip_code_prefix,
    seller_city,
    seller_state,
    COUNT(*) AS seller_count
FROM bronze.sellers
WHERE seller_zip_code_prefix IN (
    '22790', '22793', '37540', '88075', '13820'
)
GROUP BY seller_zip_code_prefix, seller_city, seller_state
ORDER BY seller_zip_code_prefix, seller_count DESC;
-- Result (mix of real neighbouring towns and formatting variants):
--   13820: jaguariuna SP (2), monte alegre do sul SP (1)
--   22790: rio de janeiro RJ (4), "04482255" RJ (1)
--   22793: rio de janeiro RJ (3), "rio de janeiro, rio de janeiro, brasil" RJ (1)
--   37540: santa rita do sapucai MG (6), sao paulo SP (1)
--   88075: florianopolis SP (1), sao jose SC (1)


-- ============================================================================
-- 5. SELLER_STATE
-- Expected: two-letter uppercase Brazilian state abbreviation.
-- ============================================================================

-- 5.1 Completeness and surrounding spaces
SELECT
    COUNT(*) FILTER (WHERE seller_state IS NULL) AS null_rows,
    COUNT(*) FILTER (WHERE seller_state = '') AS empty_rows,
    COUNT(*) FILTER (
        WHERE seller_state <> TRIM(seller_state)
    ) AS padded_rows
FROM bronze.sellers;
-- Result: 0 / 0 / 0

-- 5.2 Distinct state count and format
SELECT
    COUNT(DISTINCT seller_state) AS distinct_states,
    COUNT(*) FILTER (
        WHERE seller_state !~ '^[A-Z]{2}$'
    ) AS invalid_format_rows
FROM bronze.sellers;
-- Result: 23 / 0

-- 5.3 Values outside the list of Brazilian state abbreviations
SELECT
    seller_state,
    COUNT(*) AS row_count
FROM bronze.sellers
WHERE seller_state NOT IN (
    'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO',
    'MA', 'MT', 'MS', 'MG', 'PA', 'PB', 'PR', 'PE', 'PI',
    'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO'
)
GROUP BY seller_state
ORDER BY seller_state;
-- Result: 0 rows (all codes are valid)

-- 5.4 Seller distribution by state
SELECT
    seller_state,
    COUNT(*) AS seller_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM bronze.sellers
GROUP BY seller_state
ORDER BY seller_count DESC, seller_state;
-- Result: SP 1,849 (59.74%), PR 349 (11.28%), MG 244 (7.88%), SC 190 (6.14%),
--   RJ 171 (5.53%), RS 129 (4.17%), then 17 states with 40 or fewer sellers.
--   AL, AP, RR and TO have no sellers. Ten states have 5 or fewer sellers.


-- ============================================================================
-- 6. CROSS-COLUMN CONSISTENCY
-- These checks identify postal prefixes associated with conflicting locations.
-- A conflict is a review item, not automatic proof that a row is incorrect.
-- ============================================================================

-- 6.1 Postal prefixes associated with more than one state
SELECT
    seller_zip_code_prefix,
    COUNT(DISTINCT seller_state) AS distinct_states
FROM bronze.sellers
GROUP BY seller_zip_code_prefix
HAVING COUNT(DISTINCT seller_state) > 1
ORDER BY distinct_states DESC, seller_zip_code_prefix;
-- Result: 17 prefixes (85960 has 3 states, the other 16 have 2)

-- 6.2 Postal prefixes associated with more than one state: inspect the rows
SELECT
    seller_zip_code_prefix,
    seller_city,
    seller_state,
    COUNT(*) AS seller_count
FROM bronze.sellers
WHERE seller_zip_code_prefix IN (
    SELECT seller_zip_code_prefix
    FROM bronze.sellers
    GROUP BY seller_zip_code_prefix
    HAVING COUNT(DISTINCT seller_state) > 1
)
GROUP BY seller_zip_code_prefix, seller_city, seller_state
ORDER BY seller_zip_code_prefix, seller_count DESC;
-- Result: the city is the same on every row of a prefix; only the state differs.
--   SP is one of the states in 16 of the 17 prefixes. The exception is
--   21210 (RN vs RJ). Examples: 80240 curitiba PR (3) / SP (1);
--   95076 caxias do sul RS (1) / SP (1); 85960 marechal candido rondon PA, PR, SP.
-- Hypothesis: SP may be a default or head-office value. Not provable from this data.

-- 6.3 Postal prefixes associated with multiple cities and/or states:
-- inspect the complete location combinations.
SELECT
    seller_zip_code_prefix,
    seller_city,
    seller_state,
    COUNT(*) AS seller_count
FROM bronze.sellers
WHERE seller_zip_code_prefix IN (
    SELECT seller_zip_code_prefix
    FROM bronze.sellers
    GROUP BY seller_zip_code_prefix
    HAVING COUNT(DISTINCT seller_city) > 1
)
GROUP BY seller_zip_code_prefix, seller_city, seller_state
ORDER BY seller_zip_code_prefix, seller_count DESC;
-- Result: mix of genuine neighbouring towns and formatting variants (see 4.10).

-- 6.4 Seller state compared with the customers' state for the same prefix.
-- Customers have 0 zip-to-state conflicts, so they serve as a reference.
-- This is the basis of the Silver flag is_state_zip_mismatch.
WITH ref AS (
    SELECT
        customer_zip_code_prefix AS zip,
        MIN(customer_state) AS state
    FROM bronze.customers
    GROUP BY customer_zip_code_prefix
)
SELECT
    s.seller_state,
    r.state AS customer_state,
    COUNT(*) AS row_count
FROM bronze.sellers AS s
JOIN ref AS r
    ON r.zip = s.seller_zip_code_prefix
WHERE s.seller_state <> r.state
GROUP BY s.seller_state, r.state
ORDER BY row_count DESC;
-- Result: 35 rows in total (about 1.13% of sellers).
--   SP vs PR 10, SP vs SC 7, SP vs MG 6, SP vs RJ 4, SP vs RS 3,
--   SP vs DF 1, SP vs ES 1, SP vs BA 1, PA vs PR 1, RN vs RJ 1.
--   Seller state is SP in 33 of the 35 rows (SP is 59.74% of all sellers).
-- Hypothesis: SP entered as a default or head-office value. Not confirmed.


-- ============================================================================
-- 7. SUMMARY OF RESULTS
-- ============================================================================
-- Rows / distinct seller_id ............... 3,095 / 3,095
-- Distinct zip prefixes ................... 2,246 (537 used by several sellers)
-- Distinct cities (raw / lower / unaccent)  611 / 611 / 610
-- Distinct states ......................... 23
-- Suspicious city rows (final rule) ....... 36
-- Zip prefixes with more than one state ... 17
-- Zip prefixes with more than one city .... 34
-- Seller state differs from customers ..... 35
-- Orphan items / sellers without items .... 0 / 0
--
-- Decision: keep raw values in Bronze. Silver applies TRIM, LOWER, UNACCENT
-- (city), UPPER (state) and adds is_city_suspicious and is_state_zip_mismatch.
-- No value is corrected.

-- ============================================================================
-- END OF PROFILING SCRIPT
-- ============================================================================
