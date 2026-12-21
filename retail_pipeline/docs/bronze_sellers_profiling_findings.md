# Olist `bronze.sellers`: Data Profiling Report

| | |
|---|---|
| **Layer** | Bronze (raw data), then Silver (cleaned data) |
| **Table** | `bronze.sellers` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Rows** | 3,095 (one row per seller) |
| **Columns** | 4, all stored as TEXT |
| **Status** | Profiling completed. Silver procedures written. |

---

## 1. Summary in plain English

This table lists the 3,095 sellers who sell on the Olist marketplace. Each seller has an ID, a postal-code prefix, a city and a state.

**The short version**

- The seller IDs are perfect: unique, complete, correctly formatted, and every seller sells at least one item.
- The postal codes and the state codes have a valid format.
- The **city** column is messy. Sellers appear to have typed their own city, so some values contain extra text, such as a state code, a slash, an email address or a number.
- In a few places the **state** does not match the postal code. In most of those cases the wrong-looking state is `SP`.
- Nothing is deleted or corrected. The raw data stays untouched in Bronze. The Silver layer standardises the text and adds two **flag columns** that mark the doubtful rows, so people can decide what to do with them.

## 2. Terms used in this report

| Term | Meaning |
|---|---|
| **Bronze** | The raw table, exactly as loaded. Never changed. |
| **Silver** | The cleaned copy: standard text, proper types, plus flag columns. |
| **Flag** | A 0/1 column. `1` means "this row has a possible problem". The value itself is not changed. |
| **Zip prefix** | The first 5 digits of a Brazilian postal code (CEP). |
| **Orphan** | A row that points to something that doesn't exist, for example an item whose seller is missing from the sellers table. |
| **Hypothesis** | A likely explanation that the data cannot prove. Marked as such below. |
| **Review item** | Something unusual that is not necessarily wrong. |

## 3. Table overview

| Column | What it holds | Stored as |
|---|---|---|
| `seller_id` | The seller's unique ID (32 characters) | TEXT |
| `seller_zip_code_prefix` | 5-digit postal prefix | TEXT |
| `seller_city` | City name | TEXT |
| `seller_state` | 2-letter state code | TEXT |

## 4. How the data was checked

Every column went through the same checklist:

1. Are there missing values (NULL)?
2. Are there empty strings?
3. Are there extra spaces at the start or end?
4. Is the format right (length, characters)?
5. Is it unique, where it should be?
6. Do the values make sense (ranges, valid lists, spelling)?

Then the columns were compared with each other, and with the `order_items` and `customers` tables.

## 5. Column findings

### 5.1 `seller_id`: clean

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Rows / distinct IDs | 3,095 / 3,095 |
| Length | 32 for every row |
| Characters other than lowercase letters and digits | 0 |
| Items whose seller is missing from this table | 0 |
| Sellers with no items | 0 |

Every ID is unique, so it works as the primary key. Every item in `order_items` has a matching seller, and every seller has at least one item. This also means `order_items` contains 3,095 distinct sellers.

**Decision:** keep as it is. It becomes the primary key in Silver.
**Status:** Closed

### 5.2 `seller_zip_code_prefix`: clean, with one design note

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Length | 5 for every row |
| Values that are not exactly 5 digits | 0 |
| Distinct prefixes | 2,246 |
| Prefixes used by more than one seller | 537 |
| Rows whose prefix starts with `0` | 1,027 |

- **Leading zeros are kept.** 1,027 rows start with `0`, so the column must stay text. If it were converted to a number, `01207` would become `1207` and the data would be wrong.
- **Many sellers share a prefix.** The most common is `14940`, used by **49 sellers**, and all 49 are in the city of Ibitinga. A prefix is an area, not an address, so sharing is normal. Possible reason (hypothesis): Ibitinga is a known textile-production hub.

**Decision:** keep raw. In Silver keep as `CHAR(5)`.
**Status:** Closed

### 5.3 `seller_city`: needs attention

**What is fine**

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Values that are not lowercase | 0 |
| Distinct cities (raw / lowercase / without accents) | 611 / 611 / 610 |

**Finding 1: 36 rows contain more than a city name (about 1.2% of sellers)**

Sellers seem to have typed free text with no validation (hypothesis). Examples from the data:

| What was typed | Problem |
|---|---|
| `pinhais/pr` | State code added after a slash |
| `sao paulo - sp` (3 rows) | State code added after a hyphen |
| `sp` (4 rows), `sp / sp` | The state typed instead of a city |
| `carapicuiba / sao paulo` | State name added |
| `novo hamburgo, rio grande do sul, brasil` | State and country added |
| `rio de janeiro \rio de janeiro` | Backslash typo |
| `santa barbara d´oeste` (2 rows) | Wrong apostrophe character |
| `arraial d'ajuda (porto seguro)` | Extra text in brackets (a real place with a formatting variant) |
| `04482255` | A number in the city column |
| `vendas@creditparts.com.br` | An email address in the city column |
| `sbc/sp` | An abbreviation (probably São Bernardo do Campo; not confirmed) |

How the 36 are found: 23 rows contain special characters (`/ , \ @ ´`, digits or brackets), and the other 13 are caught because a state code is typed at the end of the city name.

The rule was tested in both directions. It misses none of the rows that the earlier state-code search found, and the list it catches contains no normal city names.

**Why it matters:** these values break grouping and joining. For example, `sao paulo`, `sao paulo - sp` and `sao paulo / sao paulo` would count as three different cities.

**Finding 2: one accented spelling**

`são paulo` (1 row) has an accent. Customers use `sao paulo` without one. This is why the distinct count falls from 611 to 610 once accents are removed. Removing accents in Silver fixes it.

**Finding 3: the same zip prefix with different cities (34 prefixes)**

This is a mix of two things (hypothesis, based on a sample of five prefixes):

- Genuine neighbouring towns that share a prefix (for example `13820`: jaguariuna and monte alegre do sul).
- Formatting variants of one city (for example `22793`: `rio de janeiro` and `rio de janeiro, rio de janeiro, brasil`).

So not every one of these 34 is an error.

**Decision:** keep raw in Bronze. In Silver, trim, lowercase and remove accents, and add the flag `is_city_suspicious`. No city is corrected, because values such as `sbc/sp` or `04482255` cannot be fixed with a rule.
**Status:** Closed (with flags)

### 5.4 `seller_state`: valid format, but some values look wrong

| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Not 2 uppercase letters | 0 |
| Not a valid Brazilian state code | 0 |
| Distinct states | 23 |

**Distribution**

| State | Sellers | Share |
|---|---:|---:|
| SP | 1,849 | 59.74% |
| PR | 349 | 11.28% |
| MG | 244 | 7.88% |
| SC | 190 | 6.14% |
| RJ | 171 | 5.53% |
| RS | 129 | 4.17% |
| 17 other states | 163 | 5.27% |

SP holds almost 60% of sellers. That is a concentration, not an error. Four states (AL, AP, RR, TO) have no sellers. Ten states have 5 or fewer sellers, so no conclusions should be drawn from those.

**Finding 4: the state sometimes disagrees with the zip prefix**

Two checks were run:

1. **Within sellers:** 17 zip prefixes appear with more than one state, and the city is the same on both rows. Examples: `80240` is curitiba in PR (3 rows) and in SP (1 row); `95076` is caxias do sul in RS and in SP; `85960` is marechal candido rondon in three states (PA, PR, SP).
2. **Against customers:** the customers table has zero zip-to-state conflicts, so it makes a fair reference. 35 seller rows (about 1.13%) have a state that differs from the customers' state for the same prefix.

**The pattern:** `SP` is one of the states in **16 of the 17** conflicting prefixes, and it is the seller's state in **33 of the 35** customer disagreements (PR 10, SC 7, MG 6, RJ 4, RS 3, DF/ES/BA 1 each). The two others are `PA` vs `PR` and `RN` vs `RJ`.

**How to read it:** SP is 59.74% of all sellers, so some overlap is expected by chance. About 94% is clearly higher than that. One possible reason (hypothesis, not provable from this data) is that `SP` is filled in as a default or head-office value. Another is that a seller registered a branch zip with a head-office state.

**Why the state is not corrected:** the data cannot show which value is right, so the state stays as it is, and the row is flagged.

**Decision:** keep raw. In Silver apply TRIM and UPPER, type `CHAR(2)`, and add the flag `is_state_zip_mismatch`.
**Status:** Closed (with flags)

## 6. Table-level findings

| Area | Finding |
|---|---|
| Primary key | `seller_id`: 3,095 distinct values in 3,095 rows |
| Link to items | No orphans in either direction |
| Missing values | None in any column |
| City quality | 36 rows with extra text, 1 accented value |
| State quality | 35 rows disagree with customers for the same zip prefix |
| Concentration | SP has 59.74% of sellers; zip `14940` (Ibitinga) has 49 |

## 7. Rules for people using this data

1. Join sellers to items on `seller_id`.
2. Do not identify a city by its name alone. Use zip prefix and state together, and keep in mind that the state can be wrong on some rows.
3. Filter or review rows where `is_city_suspicious = 1` before grouping by city.
4. Treat `seller_state` carefully when `is_state_zip_mismatch = 1`.
5. Keep the zip prefix as text.
6. Never publish the email address found in the city column (it is contact data in the wrong field).

## 8. Silver layer: what the procedure does

The script is `silver_sellers_load_and_validate.sql`. It contains one table and two procedures.

### 8.1 The table: `silver.silver_sellers`

| Column | Type | Rule |
|---|---|---|
| `seller_id` | TEXT, primary key | TRIM |
| `seller_zip_code_prefix` | CHAR(5) | TRIM (keeps leading zeros) |
| `seller_city` | TEXT | TRIM, lowercase, accents removed |
| `seller_state` | CHAR(2) | TRIM, uppercase |
| `is_city_suspicious` | INTEGER (0/1) | 1 if the original city has special characters or a state code at the end |
| `is_state_zip_mismatch` | INTEGER (0/1) | 1 if the customers' state for the same zip prefix is different |

### 8.2 `silver.load_sellers()`: builds the table

Step by step:

1. Stops with a clear message if `silver.silver_customers` is empty, because the state flag needs it.
2. Empties the Silver table, so each run is a full reload with no duplicates.
3. Reads Bronze (never changes it) and cleans the text.
4. Calculates the two flags from the **original** city text. If the flag were calculated after cleaning, the accent and apostrophe changes could hide some of the problems.
5. Compares the Bronze and Silver row counts and stops with an error if they differ.

### 8.3 `silver.validate_sellers()`: checks the result

It compares 13 numbers with this report and prints PASS or FAIL for each. It stops with an error if any check fails.

| Check | Expected |
|---|---|
| Row count equals Bronze | 3,095 |
| Total rows | 3,095 |
| Distinct `seller_id` | 3,095 |
| Distinct zip prefixes | 2,246 |
| Distinct cities (after cleaning) | 610 |
| Distinct states | 23 |
| NULL values | 0 |
| Zip not 5 digits | 0 |
| State not 2 uppercase letters | 0 |
| City not lowercase | 0 |
| `is_city_suspicious` total | 36 |
| `is_state_zip_mismatch` total | 35 |
| Silver items without a seller | 0 |

The expected numbers come from this profiling, so they only fit the current Olist extract. In a live pipeline, use rules such as "no NULL IDs" instead of fixed counts.

### 8.4 How to run it

```sql
CALL silver.load_orders();
CALL silver.load_customer();
CALL silver.load_order_items();
CALL silver.load_sellers();
CALL silver.validate_sellers();
```

Use the procedure names you already have for orders, customers and order_items. The PASS and FAIL lines appear in the Messages tab of your SQL tool, not in the results grid.

## 9. Limits of this analysis

- Every explanation marked "hypothesis" is a possibility, not a fact. The data can show a pattern but not its cause.
- The customers table is a reference for the state check, not proof of the right answer.
- The 34 multi-city prefixes were only sampled, not all inspected.
- Values like `sbc/sp` and `04482255` could be fixed only with outside knowledge, so they are flagged and left alone.

## 10. Summary

| Column | Status | Silver handling |
|---|---|---|
| `seller_id` | Closed | Primary key |
| `seller_zip_code_prefix` | Closed | CHAR(5), keep zeros |
| `seller_city` | Closed (flagged) | TRIM, LOWER, UNACCENT, `is_city_suspicious` |
| `seller_state` | Closed (flagged) | TRIM, UPPER, CHAR(2), `is_state_zip_mismatch` |

`bronze.sellers` is understood and documented. Bronze stays untouched, and Silver standardises the text and flags the 36 city rows and 35 state rows that need a second look.