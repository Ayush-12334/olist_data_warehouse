# Olist `bronze.customers`: Data Profiling Report

| | |
|---|---|
| **Layer** | Bronze |
| **Table** | `bronze.customers` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Rows** | 99,441 |
| **Columns** | 5 (all stored as TEXT) |
| **Status** | Profiling completed |

---

## 1. Objective

Understand the structure and quality of `bronze.customers`, validate each column, explain why `customer_id` is unique while `customer_unique_id` repeats, and define how the Silver layer should handle the data. Bronze values are never modified during profiling. Findings are documented and handled in Silver.

The executable queries are kept in `sql/profiling/03_customers_profiling.sql`.

## 2. Table Overview

| Column | Bronze type | Role |
|---|---|---|
| `customer_id` | TEXT | Key issued per order; primary key of this table; joins to `bronze.orders` |
| `customer_unique_id` | TEXT | Identifies the real person; repeats when a person orders more than once |
| `customer_zip_code_prefix` | TEXT | 5-digit postal prefix |
| `customer_city` | TEXT | City name |
| `customer_state` | TEXT | 2-letter Brazilian state code |

## 3. Profiling Method

Each column was checked for: NULL values, empty strings, leading/trailing spaces, length, format, distinct counts and value distribution. Relationship checks were then run between columns and against `bronze.orders`.

## 4. Column Findings

### 4.1 `customer_id`

**Checks:** row count, NULL, empty string, leading/trailing spaces, uniqueness, length, character pattern, referential integrity against `bronze.orders`.

| Check | Result |
|---|---|
| Total rows | 99,441 |
| NULL / empty / padded | 0 / 0 / 0 |
| Distinct values | 99,441 (unique) |
| Length and character pattern | No violations |
| Orders with no matching customer | 0 |

**Interpretation:** `customer_id` is generated per order, so it is unique per row. It is the join key between `orders` and `customers`.

**Decision:** keep raw in Bronze. Primary key in Silver.
**Status:** Closed

### 4.2 `customer_unique_id`

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Length (min / max) | 32 / 32 |
| Distinct values | 96,096 |
| Distinct `customer_id` | 99,441 |

**Orders per person**

| Orders | People |
|---:|---:|
| 1 | 93,099 |
| 2 | 2,745 |
| 3 | 203 |
| 4 | 30 |
| 5 | 8 |
| 6 | 6 |
| 7 | 3 |
| 9 | 1 |
| 17 | 1 |

**Reconciliation:** 93,099 + 2,997 repeat customers = 96,096 people. 99,441 rows − 96,096 people = 3,345 repeat-order rows. Repeat customers are about 3.1% of all people.

**Review items (not errors):** two people have many orders.

| customer_unique_id | Orders | City | First order | Last order |
|---|---:|---|---|---|
| `8d50f5ea...` | 17 | sao paulo | 2017-05-15 | 2018-08-20 |
| `3e43e610...` | 9 | praia grande | 2017-09-18 | 2018-02-27 |

Both stay in one city and their orders are spread over several months, so this is not a duplicate load. Possible reasons (hypothesis only): reseller, business buyer or shared account. This cannot be confirmed from the data alone.

**Interpretation:** repeats are expected by design. No deduplication.
**Decision:** keep raw in Bronze. Keep both ID columns in Silver: `customer_id` for joins to orders, `customer_unique_id` for counting real customers.
**Status:** Closed

### 4.3 `customer_zip_code_prefix`

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Length (min / max) | 5 / 5 |
| Distinct values | 14,994 |
| Non 5-digit values | 0 |

**Leading zeros:** prefixes such as `06810` and `06813` are present with 5 characters, so leading zeros are preserved in Bronze.

**Interpretation:** not unique by design; many customers share a prefix.
**Decision:** keep raw in Bronze. In Silver keep as TEXT (or CHAR(5)). Never convert to INTEGER, which would drop the leading zeros.
**Status:** Closed

### 4.4 `customer_city`

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Not lowercase | 0 |
| Distinct values (raw / lower+trim / unaccented) | 4,119 / 4,119 / 4,119 |
| Unexpected characters | 1 value: `quilometro 14 do mutum` (1 row) |

The three equal distinct counts show there are no case, spacing or accent variants. The one flagged value contains digits and looks like a real place name or an entry quirk. It is marked **review, not error**.

**Top cities**

| City | Rows |
|---|---:|
| sao paulo | 15,540 |
| rio de janeiro | 6,882 |
| belo horizonte | 2,773 |
| brasilia | 2,131 |
| curitiba | 1,521 |
| campinas | 1,444 |
| porto alegre | 1,379 |
| salvador | 1,245 |
| guarulhos | 1,189 |
| sao bernardo do campo | 938 |

**Review item: zip prefixes with more than one city.** Several prefixes map to 2 cities, and `45816` maps to 3. Because the spelling is clean, this is likely neighbouring municipalities sharing a 5-digit prefix (hypothesis; not confirmed from the data alone). City must not be derived from zip prefix.

**Decision:** keep raw in Bronze. In Silver apply TRIM and LOWER (no effect expected). No city correction.
**Status:** Closed

### 4.5 `customer_state`

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Not 2 uppercase letters | 0 |
| Not a valid Brazilian state code | 0 |
| Distinct values | 27 (26 states + DF) |

**Distribution**

| State | Rows | Share |
|---|---:|---:|
| SP | 41,746 | 41.98% |
| RJ | 12,852 | 12.92% |
| MG | 11,635 | 11.70% |
| RS | 5,466 | 5.50% |
| PR | 5,045 | 5.07% |
| ... | ... | ... |
| AP | 68 | 0.07% |
| RR | 46 | 0.05% |

SP, RJ and MG lead, as expected. The smallest state (RR, 46 rows) is low but plausible.

**Cross-column checks**

| Check | Result |
|---|---|
| Zip prefixes mapped to more than one state | 0 |
| City names that appear in more than one state | Yes, e.g. `bonito`, `vera cruz`, `sao francisco`, `boa esperanca` (4 states each) |

City names repeat across states because Brazilian municipalities commonly share names (many are named after saints or popular places). These are different towns, not one town in several states. The zip-to-state result (0 conflicts) supports this.

**Decision:** keep raw in Bronze. In Silver apply TRIM and UPPER, type CHAR(2).
**Status:** Closed

## 5. Table-Level Findings

| Area | Finding |
|---|---|
| Primary key | `customer_id`: 99,441 distinct values in 99,441 rows |
| Person vs order | 96,096 people, 99,441 order-level records |
| Referential integrity | Every `orders.customer_id` exists in `customers` (0 orphans) |
| Data quality | No NULLs, empty strings or padded values in any column |
| Consistency | State is consistent per zip prefix; city names are not unique across states |

## 6. Rules for Downstream Use

1. Join `orders` to `customers` on `customer_id`.
2. Count customers with `COUNT(DISTINCT customer_unique_id)`, never `customer_id`.
3. Never identify a city by name alone. Use (city, state) or the zip prefix.
4. Never derive city from zip prefix.
5. Keep the zip prefix as text.

## 7. Silver Layer Rules

| Column | Bronze | Silver | Rule |
|---|---|---|---|
| `customer_id` | TEXT | TEXT, primary key | TRIM |
| `customer_unique_id` | TEXT | TEXT | TRIM; no deduplication |
| `customer_zip_code_prefix` | TEXT | CHAR(5) | TRIM; keep leading zeros |
| `customer_city` | TEXT | TEXT | TRIM, LOWER; no correction |
| `customer_state` | TEXT | CHAR(2) | TRIM, UPPER |

No data-quality flags are required for this table, because no column contains invalid values.

**Validation targets for the Silver load**

| Check | Expected |
|---|---|
| Row count (equals Bronze) | 99,441 |
| Distinct `customer_id` | 99,441 |
| Distinct `customer_unique_id` | 96,096 |
| Distinct zip prefixes | 14,994 |
| Distinct cities | 4,119 |
| Distinct states | 27 |
| Zip prefix length | 5 for every row |
| State format | 2 uppercase letters for every row |
| `customer_id` values missing from `bronze.customers` but present in `silver_orders` | 0 |

## 8. Summary

| Column | Status |
|---|---|
| `customer_id` | Closed |
| `customer_unique_id` | Closed |
| `customer_zip_code_prefix` | Closed |
| `customer_city` | Closed |
| `customer_state` | Closed |

`bronze.customers` is clean. Bronze is unchanged, and the Silver layer standardises text and types only.
