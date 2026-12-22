# Olist `bronze.product_category_name_translation`: Data Profiling Report

| | |
|---|---|
| **Layer** | Bronze (raw data), then Silver (cleaned data) |
| **Table** | `bronze.product_category_name_translation` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Rows** | 71 (one row per category) |
| **Columns** | 2, both stored as TEXT |
| **Status** | Profiling completed. Silver procedures written. |

---

## 1. Summary in plain English

This is a small lookup table. Product categories in the `products` table are written in Portuguese (for example `cama_mesa_banho`). This table gives the English name for each one, so reports can show English labels.

**The short version**

- The table is clean: no missing values, no empty values, no extra spaces, no spelling variants, and every name follows the same format.
- Each Portuguese name appears once, so it works as a key.
- It does not cover every category used by products. **2 of the 73 categories are missing a translation**, which affects 13 products.
- Every translation in the table is used by at least one product, so there are no spare rows.
- Nothing is changed in Bronze. Silver only trims and lowercases the text (no effect is expected) and sets the Portuguese name as the primary key.

## 2. Terms used in this report

| Term | Meaning |
|---|---|
| **Bronze** | The raw table, exactly as loaded. Never changed. |
| **Silver** | The cleaned copy, with a primary key and validated format. |
| **Lookup table** | A small table used to translate or decode values in a bigger table. |
| **Key** | A column whose values are unique, so each row can be found by it. |
| **Review item** | Something unusual that is not necessarily wrong. |

## 3. Table overview

| Column | What it holds |
|---|---|
| `product_category_name` | The category name in Portuguese |
| `product_category_name_english` | The same category in English |

## 4. How the data was checked

Each column was checked for missing values, empty strings, extra spaces, length, format and spelling variants. Then the table was compared with `products` to see how well it covers the categories in use.

## 5. Findings

### 5.1 Size and keys

| Check | Result |
|---|---|
| Rows | 71 |
| Distinct Portuguese names | 71 |
| Distinct English names | 71 |

Every Portuguese name is unique, and every English name is unique. No two categories share one English name.

### 5.2 Completeness and spacing

| Column | NULL | Empty | Padded | Min length | Max length |
|---|---:|---:|---:|---:|---:|
| `product_category_name` | 0 | 0 | 0 | 3 | not recorded |
| `product_category_name_english` | 0 | 0 | 0 | 3 | 39 |

### 5.3 Format

Both columns were checked against the pattern "lowercase words joined by underscores, with an optional trailing number". No value breaks it in either column (0 and 0). The pattern allows a trailing number because two real categories end in one (`eletrodomesticos_2`, `casa_conforto_2`).

### 5.4 Spelling variants

The distinct count of English names is 71 both before and after lowercasing and trimming. There are no case or spacing variants.

### 5.5 Coverage of products

| Check | Result |
|---|---|
| Distinct categories used by products | 73 |
| Categories with a translation | 71 |
| Categories without a translation | 2 |
| Products affected | 13 |
| Translations not used by any product | 0 |

**The two categories without a translation:**

| Category | Products |
|---|---:|
| `portateis_cozinha_e_preparadores_de_alimentos` | 10 |
| `pc_gamer` | 3 |

The numbers agree: 71 translations plus 2 untranslated categories equals the 73 categories in use.

**Why it matters:** a report that shows English category names will have 13 products with no English label. Do not invent a translation for them. A person who knows the business should supply one, or the report should show the Portuguese name for those two.

**Possible reason (hypothesis):** the table was created before these two categories were added. The data cannot confirm it.

## 6. Table-level summary

| Area | Finding |
|---|---|
| Key | `product_category_name`: 71 distinct values in 71 rows |
| Missing values | None |
| Format | Consistent in both columns |
| Coverage | 71 of 73 categories in use (97.3%) |
| Spare rows | None |

## 7. Rules for people using this data

1. Join products to this table on `product_category_name`, with a LEFT JOIN so the 13 untranslated products and the products with no category are not dropped.
2. Expect a missing English name for `pc_gamer` and `portateis_cozinha_e_preparadores_de_alimentos`.
3. Expect no English name for the 610 products that have no category at all (see the products report).

## 8. Silver layer: what the procedure does

The script is `silver_category_translation_load_and_validate.sql`. It contains one table and two procedures.

### 8.1 The table: `silver.silver_product_category_translation`

| Column | Type | Rule |
|---|---|---|
| `product_category_name` | TEXT, primary key | TRIM, lowercase |
| `product_category_name_english` | TEXT, not null | TRIM, lowercase |

TRIM and lowercase should change nothing, because Bronze is already clean. They are applied so the Silver rule is the same for every table.

### 8.2 `silver.load_product_category_translation()`: builds the table

1. Empties the Silver table, so each run is a full reload.
2. Reads Bronze (never changes it) and loads the cleaned rows.
3. Compares the Bronze and Silver row counts and stops with an error if they differ.

### 8.3 `silver.validate_product_category_translation()`: checks the result

It compares 12 numbers with this report and prints PASS or FAIL for each. It stops with an error if any check fails.

| Check | Expected |
|---|---|
| Row count equals Bronze | 71 |
| Total rows | 71 |
| Distinct Portuguese names | 71 |
| Distinct English names | 71 |
| NULL values | 0 |
| Portuguese format violations | 0 |
| English format violations | 0 |
| Names not lowercase | 0 |
| Minimum English name length | 3 |
| Maximum English name length | 39 |
| Product categories without translation | 2 |
| Translations not used by any product | 0 |

The last two checks read `silver.silver_products`, so that table must be loaded first. The expected numbers fit the current Olist extract only.

### 8.4 How to run it

```sql
CALL silver.load_products();
CALL silver.load_product_category_translation();
CALL silver.validate_product_category_translation();
```

The PASS and FAIL lines appear in the Messages tab of your SQL tool, not in the results grid.

## 9. Limits of this analysis

- The explanation for the two missing translations is a hypothesis.
- The maximum length of the Portuguese names was not recorded.
- The English names were checked for format, not for translation quality.

## 10. Summary

| Column | Status | Silver handling |
|---|---|---|
| `product_category_name` | Closed | Primary key, TRIM, lowercase |
| `product_category_name_english` | Closed | NOT NULL, TRIM, lowercase |

`bronze.product_category_name_translation` is clean and documented. Bronze stays untouched. The only issue is coverage: 2 of the 73 categories used by products have no English name, which affects 13 products.    