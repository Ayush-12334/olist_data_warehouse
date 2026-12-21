# Olist `bronze.products`: Data Profiling Report
 
| | |
|---|---|
| **Layer** | Bronze (raw data), then Silver (cleaned data) |
| **Table** | `bronze.products` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Rows** | 32,951 (one row per product) |
| **Columns** | 9, all stored as TEXT |
| **Status** | Profiling completed. Silver procedures written. |
 
---
 
## 1. Summary in plain English
 
This table describes the 32,951 products sold on the Olist marketplace. For each product it holds a category, the length of its name and description, the number of photos, its weight and its package size.
 
**The short version**
 
- The product IDs are clean: unique, complete, and every product has been sold at least once.
- Every number column is stored as text, and every value in them is a plain whole number. There are no empty, padded or invalid values.
- About 1.85% of products (610) have no category, name length, description length or photo count. These four fields are missing together, which looks like an incomplete catalogue entry.
- Two products have no weight or package size.
- Four products have a weight of 0 g, which is impossible for a physical product.
- Nothing is deleted or corrected. Bronze stays untouched. The Silver layer converts the numbers to real numbers and adds four flag columns that mark the doubtful rows.
 
## 2. Terms used in this report
 
| Term | Meaning |
|---|---|
| **Bronze** | The raw table, exactly as loaded. Never changed. |
| **Silver** | The cleaned copy: proper types, standard text, plus flag columns. |
| **Flag** | A 0/1 column. `1` means "this row has a possible problem". The value itself is not changed. |
| **NULL** | A missing value. |
| **Orphan** | A row that points to something that does not exist. |
| **Hypothesis** | A likely explanation that the data cannot prove. Marked as such below. |
| **Review item** | Something unusual that is not necessarily wrong. |
 
## 3. Table overview
 
| Column | What it holds |
|---|---|
| `product_id` | The product's unique ID (32 characters) |
| `product_category_name` | Category, in Portuguese (for example `cama_mesa_banho`) |
| `product_name_lenght` | Number of characters in the product name |
| `product_description_lenght` | Number of characters in the description |
| `product_photos_qty` | Number of photos |
| `product_weight_g` | Weight in grams |
| `product_length_cm` | Package length in cm |
| `product_height_cm` | Package height in cm |
| `product_width_cm` | Package width in cm |
 
The source misspells `lenght` in two column names. Bronze keeps the original spelling. Silver renames them to `length`.
 
## 4. How the data was checked
 
Every column went through the same checklist: missing values, empty strings, extra spaces, format, ranges and unusual values. Then the columns were compared with each other, and with `order_items` and the category translation table.
 
One rule matters for this table: the number columns are text, so every MIN and MAX is calculated **after** converting to a number. Text is sorted alphabetically, so `99` would otherwise rank above `118`.
 
## 5. Column findings
 
### 5.1 `product_id`: clean
 
| Check | Result |
|---|---|
| NULL / empty / padded | 0 / 0 / 0 |
| Rows / distinct IDs | 32,951 / 32,951 |
| Length | 32 for every row |
| Order items with no matching product | 0 |
| Products never sold | 0 |
 
Every ID is unique, and the table holds exactly the products that appear in `order_items`.
 
**Decision:** keep as it is. It becomes the primary key in Silver.
**Status:** Closed
 
### 5.2 `product_category_name`: valid, with a block of missing values
 
| Check | Result |
|---|---|
| NULL | 610 (1.85%) |
| Empty / padded | 0 / 0 |
| Distinct categories | 73 |
| Distinct after lowercasing | 73 (no spelling variants) |
| Names that break the pattern "lowercase words joined by underscores" | 2 |
| Categories with no translation | 2 (13 products) |
 
- **Two categories end in a digit:** `eletrodomesticos_2` (90 products) and `casa_conforto_2` (5 products). They have translations, so they are valid names, not errors.
- **Two categories have no translation:** `portateis_cozinha_e_preparadores_de_alimentos` (10 products) and `pc_gamer` (3 products). Reports that use English names will show these 13 products without one.
- **Largest categories:** `cama_mesa_banho` 3,029, `esporte_lazer` 2,867, `moveis_decoracao` 2,657, `beleza_saude` 2,444, `utilidades_domesticas` 2,335.
 
**Decision:** keep raw. In Silver apply TRIM, keep NULL as NULL (no default category), and flag untranslated categories.
**Status:** Closed
 
### 5.3 Name length, description length and photo count
 
| Column | NULL | Min | Max |
|---|---:|---:|---:|
| `product_name_lenght` | 610 | 5 | 76 |
| `product_description_lenght` | 610 | 4 | 3,992 |
| `product_photos_qty` | 610 | 1 | 20 |
 
- No empty, padded or invalid values, and no zero or negative values.
- Photo counts run from 1 to 20, and no product has exactly 16 photos.
- **Review item:** one product has 20 photos (a `brinquedos` product). It is the highest value, not an error.
- The 610 NULLs are the same 610 products as the missing categories (see section 6).
 
**Decision:** keep raw. In Silver convert to `INTEGER`, keep NULL as NULL.
**Status:** Closed
 
### 5.4 Weight
 
| Check | Result |
|---|---|
| NULL | 2 |
| Empty / padded / invalid | 0 / 0 / 0 |
| Min / max | 0 g / 40,425 g |
| Distinct values | 2,204 |
| Rows with weight 0 | 4 |
 
**Finding: 4 products weigh 0 g.** All four are in the `cama_mesa_banho` category. A physical product cannot weigh nothing, but the data cannot explain why (it may be a missing value stored as 0). They are a review item.
 
**Review item:** the heaviest product (40,425 g, also `cama_mesa_banho`) is far above the rest but plausible for bedding or furniture-type goods. It is not treated as an error.
 
**Decision:** keep raw. In Silver convert to `INTEGER` and add the flag `is_weight_zero`. Do not replace the zeros.
**Status:** Closed (with flag)
 
### 5.5 Package dimensions
 
| Column | NULL | Min | Max | Distinct values |
|---|---:|---:|---:|---:|
| `product_length_cm` | 2 | 7 | 105 | not recorded |
| `product_height_cm` | 2 | 2 | 105 | 102 |
| `product_width_cm` | 2 | 6 | 118 | 95 |
 
- No empty, padded, invalid, zero or negative values.
- No width above 1,000 cm. The average width is 23.20 cm.
- Inspecting the NULL rows showed that the two products without weight are the same two products without dimensions.
 
**Decision:** keep raw. In Silver convert to `INTEGER`, keep NULL, and add the flag `is_dimensions_missing`.
**Status:** Closed (with flag)
 
## 6. The missing-value block
 
The missing values do not appear at random. They fall into groups:
 
| Group | Products |
|---|---:|
| Nothing missing in these columns | 32,340 |
| Category, name length, description length and photo count missing | 609 |
| Those four **and** weight missing | 1 |
| Only weight missing | 1 |
| **Total** | **32,951** |
 
So 610 products (609 + 1) have those four fields missing together. Products sold from them: **1,603 items out of 112,650 (1.42%)**.
 
**Possible reason (hypothesis):** these products have an incomplete catalogue entry. The data shows the pattern but cannot prove the cause.
 
**What this means for use:** any report grouped by category will have a "no category" group of 610 products and 1,603 sold items. Do not fill it with a made-up category.
 
## 7. Table-level findings
 
| Area | Finding |
|---|---|
| Primary key | `product_id`: 32,951 distinct values in 32,951 rows |
| Link to items | No orphans, and every product has been sold |
| Missing values | 610 products with no catalogue fields; 2 with no weight or size |
| Zero weight | 4 products |
| Categories | 73, no spelling variants, 2 without translation |
| Data types | All numbers stored as text, all valid whole numbers |
 
## 8. Rules for people using this data
 
1. Join products to items on `product_id`.
2. Expect a "no category" group. Use `is_catalog_info_missing` to find it.
3. Do not use weight or size in calculations without excluding `is_weight_zero = 1` and `is_dimensions_missing = 1`.
4. For English category names, expect 13 products without a translation.
5. Remember that Silver spells the columns `length`, while Bronze has `lenght`.
 
## 9. Silver layer: what the procedure does
 
The script is `silver_products_load_and_validate.sql`. It contains one table and two procedures.
 
### 9.1 The table: `silver.silver_products`
 
| Column | Type | Rule |
|---|---|---|
| `product_id` | TEXT, primary key | TRIM |
| `product_category_name` | TEXT | TRIM, empty becomes NULL |
| `product_name_length` | INTEGER | Converted from text, renamed |
| `product_description_length` | INTEGER | Converted from text, renamed |
| `product_photos_qty` | INTEGER | Converted from text |
| `product_weight_g` | INTEGER | Converted from text |
| `product_length_cm` | INTEGER | Converted from text |
| `product_height_cm` | INTEGER | Converted from text |
| `product_width_cm` | INTEGER | Converted from text |
| `is_catalog_info_missing` | 0/1 | 1 if category, name length, description length or photos is missing (610) |
| `is_weight_zero` | 0/1 | 1 if weight is 0 g (4) |
| `is_dimensions_missing` | 0/1 | 1 if weight, length, height or width is missing (2) |
| `is_category_untranslated` | 0/1 | 1 if the category has no translation row (13) |
 
### 9.2 `silver.load_products()`: builds the table
 
1. Empties the Silver table, so each run is a full reload.
2. Reads Bronze (never changes it), trims the text and converts the numbers. Empty text becomes NULL.
3. Calculates the four flags.
4. Compares the Bronze and Silver row counts and stops with an error if they differ.
 
### 9.3 `silver.validate_products()`: checks the result
 
It compares 33 numbers with this report and prints PASS or FAIL for each. It stops with an error if any check fails.
 
| Group | Checks |
|---|---|
| Rows and keys | Row count equals Bronze; total 32,951; distinct IDs 32,951; distinct categories 73 |
| Missing values | NULL category, name length, description length, photos: 610 each; NULL weight, length, height, width: 2 each |
| Ranges | Max and min for weight, description, name length, photos; max and min for length, height and width |
| Quality | No negative values; no non-lowercase category |
| Flags | Catalog missing 610; weight zero 4; dimensions missing 2; category untranslated 13 |
| Relationship | Silver items without a product: 0 |
 
The expected numbers come from this profiling, so they only fit the current Olist extract.
 
### 9.4 How to run it
 
```sql
CALL silver.load_order_items();
CALL silver.load_products();
CALL silver.validate_products();
```
 
Use the procedure names you already have for order_items. The PASS and FAIL lines appear in the Messages tab of your SQL tool, not in the results grid.
 
## 10. Limits of this analysis
 
- Every explanation marked "hypothesis" is a possibility, not a fact.
- A zero weight might mean "unknown". The data cannot show which.
- The translation table is used only to check coverage. English names are not added in this layer.
 
## 11. Summary
 
| Column | Status | Silver handling |
|---|---|---|
| `product_id` | Closed | Primary key |
| `product_category_name` | Closed | TRIM, NULL kept, `is_category_untranslated` |
| `product_name_lenght` | Closed | INTEGER, renamed, `is_catalog_info_missing` |
| `product_description_lenght` | Closed | INTEGER, renamed, `is_catalog_info_missing` |
| `product_photos_qty` | Closed | INTEGER, `is_catalog_info_missing` |
| `product_weight_g` | Closed (flagged) | INTEGER, `is_weight_zero` |
| `product_length_cm`, `height`, `width` | Closed (flagged) | INTEGER, `is_dimensions_missing` |
 
`bronze.products` is understood and documented. Bronze stays untouched, and Silver standardises the types and flags the 610 incomplete products, 4 zero-weight products, 2 products without size and 13 untranslated products.
 