# Olist `bronze.order_reviews`: Data Profiling Report
 
| | |
|---|---|
| **Layer** | Bronze (raw data), then Silver (cleaned data) |
| **Table** | `bronze.order_reviews` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Rows** | 99,224 (one row per review) |
| **Columns** | 7, all stored as TEXT |
| **Status** | Profiling completed. Silver procedures written. |
 
---
 
## 1. Summary in plain English
 
This table holds the customer reviews left after an order. Each review has a score from 1 to 5, an optional short title, an optional written message, and two dates (when the review was created and when it was answered).
 
**The short version**
 
- The data is complete and well formed: no empty keys, valid scores, valid dates, no encoding damage.
- `review_id` is **not unique**. 789 review IDs appear on more than one order. The pair (`review_id`, `order_id`) is unique, so that pair is the real key.
- An order can have more than one review (up to 3), but 98,126 of 98,673 reviewed orders have exactly one.
- Most reviews have no title (88%) and most have no message (59%). Missing comments are stored as NULL.
- 74 reviews carry a creation date earlier than the order's purchase time. This is a review item.
- Nothing is deleted or corrected. Bronze stays untouched. Silver converts the types, cleans the comment text and adds two flag columns.
 
## 2. Terms used in this report
 
| Term | Meaning |
|---|---|
| **Bronze** | The raw table, exactly as loaded. Never changed. |
| **Silver** | The cleaned copy: proper types, clean text, plus flag columns. |
| **Key** | The column, or pair of columns, whose values identify exactly one row. |
| **Flag** | A 0/1 column. `1` means "this row has something worth a second look". The value itself is not changed. |
| **Orphan** | A row that points to something that does not exist. |
| **Hypothesis** | A likely explanation that the data cannot prove. Marked as such below. |
| **Review item** | Something unusual that is not necessarily wrong. |
 
## 3. Table overview
 
| Column | What it holds |
|---|---|
| `review_id` | ID of the review (32 characters) |
| `order_id` | The order the review belongs to (32 characters) |
| `review_score` | Score from 1 (worst) to 5 (best) |
| `review_comment_title` | Optional short title |
| `review_comment_message` | Optional written comment, in Portuguese |
| `review_creation_date` | When the review was created |
| `review_answer_timestamp` | When the review was answered |
 
## 4. How the data was checked
 
Every column went through the same checklist: missing values, empty strings, extra spaces, format, ranges and unusual values. The two ID columns were also checked for uniqueness and against `orders`. The dates were compared with each other and with the order dates.
 
## 5. Column findings
 
### 5.1 `review_id` and `order_id`
 
| Check | Result |
|---|---|
| NULL / empty / padded (both columns) | 0 / 0 / 0 |
| Format (32 lowercase letters or digits) | 0 violations |
| Rows | 99,224 |
| Distinct `review_id` | 98,410 |
| Distinct `order_id` | 98,673 |
| Reviews pointing to a missing order | 0 |
| Orders with no review | 768 |
 
**Finding 1: `review_id` repeats.**
 
- 789 review IDs appear more than once, adding 814 extra rows. In total 1,603 rows carry a shared review ID.
- Every repeated ID is attached to **different orders** (789 of 789). None repeats on the same order.
- The pair (`review_id`, `order_id`) has 0 repeats, and there are 0 fully identical rows. So these are not copied rows.
- A sample shows the same score and the same comment text under two different orders. **Possible reason (hypothesis):** one review attached to several orders placed by the same customer. The data shows the pattern but cannot confirm the cause.
 
**Consequence:** the key is (`review_id`, `order_id`). Counting reviews by `review_id` alone would count a shared review once, even though it belongs to several orders.
 
**Finding 2: some orders have several reviews.**
 
| Reviews on the order | Orders |
|---:|---:|
| 1 | 98,126 |
| 2 | 543 |
| 3 | 4 |
 
The average is 1.01 reviews per order. The row total checks out: 98,126 + 543 × 2 + 4 × 3 = 99,224. This is a review item, not an error.
 
**Finding 3: 768 orders have no review.** The orders table has 99,441 orders and 98,673 have a review (99,441 − 98,673 = 768). Not every customer leaves a review, so this is information only.
 
**Decision:** keep all rows. No deduplication. Key (`review_id`, `order_id`) in Silver.
**Status:** Closed
 
### 5.2 `review_score`
 
| Check | Result |
|---|---|
| NULL / empty / padded / non-integer | 0 / 0 / 0 / 0 |
| Min / max | 1 / 5 |
 
| Score | Reviews | Share |
|---:|---:|---:|
| 1 | 11,424 | 11.51% |
| 2 | 3,151 | 3.18% |
| 3 | 8,179 | 8.24% |
| 4 | 19,142 | 19.29% |
| 5 | 57,328 | 57.78% |
 
The counts add up to 99,224. The distribution leans towards 5 and 1, which is typical for review data and not an anomaly.
 
**Decision:** keep raw. In Silver convert to `INTEGER`.
**Status:** Closed
 
### 5.3 `review_comment_title` and `review_comment_message`
 
| Check | Title | Message |
|---|---:|---:|
| NULL | 87,656 | 58,247 |
| Empty string | 0 | 0 |
| Whitespace only | 2 | 27 |
| With visible text | 11,566 | 40,950 |
| With leading or trailing spaces | 1,998 | 8,120 |
| With line breaks | 0 | 3,852 |
| Longest value (characters) | 26 | 208 |
 
- Each column adds up to 99,224 rows. Missing comments are stored as NULL, never as an empty string.
- **Low scores comment more.** 76.5% of 1-star reviews have a message, against 31.2% of 4-star reviews. This is normal behaviour for reviews.
 
| Score | Reviews | With a message | Share |
|---:|---:|---:|---:|
| 1 | 11,424 | 8,744 | 76.5% |
| 2 | 3,151 | 2,145 | 68.1% |
| 3 | 8,179 | 3,556 | 43.5% |
| 4 | 19,142 | 5,970 | 31.2% |
| 5 | 57,328 | 20,535 | 35.8% |
 
- **Encoding:** no replacement characters were found, and no broken accent patterns (0). Portuguese accents display correctly. The data shows no encoding damage.
- **Personal data:** 0 messages contain an email address, and 3 match a phone-number pattern. That pattern can also match other digit sequences, so 3 is an upper estimate. Free text can hold personal details, so treat this column as sensitive.
- **Line breaks:** 3,852 messages contain them. Keep this in mind when exporting to CSV, where a line break can split one row into two.
 
**Decision:** keep raw. In Silver trim spaces and line breaks, and turn text with no visible character into NULL (this affects the 2 titles and 27 messages that are whitespace only).
**Status:** Closed
 
### 5.4 `review_creation_date` and `review_answer_timestamp`
 
| Check | Creation date | Answer timestamp |
|---|---:|---:|
| NULL / empty / padded | 0 / 0 / 0 | 0 / 0 / 0 |
| Wrong format | 0 | 0 |
| Invalid timestamp | 0 | 0 |
| Earliest | 2016-10-02 00:00:00 | 2016-10-07 18:32:28 |
| Latest | 2018-08-31 00:00:00 | 2018-10-29 12:27:35 |
 
- Answer earlier than creation: 0 rows.
- The earliest and latest creation dates are both exactly midnight, while the answer timestamps have a time of day. This suggests the creation date holds a date without a time (not checked for every row).
 
**Finding 4: 74 reviews were created before the order was placed.**
 
The creation date is earlier than the order's purchase timestamp for 74 reviews. A review cannot normally exist before the order, so this is a review item. **Possible reason (hypothesis):** because the creation date has no time of day (midnight), a review created on the same day as the purchase compares as "earlier" than a purchase made later that day. This has not been checked, so some or all of the 74 may be same-day cases.
 
**Information: 8,320 reviews were created before the order's delivery date** (counting only orders that have a delivery date). This is not an error. The review request may go out before delivery.
 
**Decision:** keep raw. In Silver convert both columns to `TIMESTAMP` and add the flag `is_review_before_purchase`.
**Status:** Closed (with flag)
 
## 6. Table-level findings
 
| Area | Finding |
|---|---|
| Key | (`review_id`, `order_id`): 99,224 distinct pairs in 99,224 rows |
| Shared reviews | 789 review IDs on several orders, 1,603 rows |
| Link to orders | No review points to a missing order. 768 orders have no review. |
| Comments | 88% of reviews have no title, 59% have no message |
| Dates | Valid and in order, except 74 reviews before the purchase time |
| Privacy | Free text may contain personal data |
 
## 7. Rules for people using this data
 
1. Join reviews to orders on `order_id`, and expect up to 3 reviews per order.
2. Never count reviews by `review_id` alone. Count rows, or distinct (`review_id`, `order_id`) pairs.
3. For an "average score per order", decide first whether to average all reviews or to use the latest one.
4. Treat `is_review_shared_across_orders = 1` rows with care: the same text may be counted several times in text analysis.
5. Keep the comment columns out of shared reports without a privacy review.
6. Use `is_review_before_purchase` before using review dates in timelines.
 
## 8. Silver layer: what the procedure does
 
The script is `silver_order_reviews_load_and_validate.sql`. It contains one table and two procedures.
 
### 8.1 The table: `silver.silver_order_reviews`
 
| Column | Type | Rule |
|---|---|---|
| `review_id` | TEXT, part of the primary key | TRIM |
| `order_id` | TEXT, part of the primary key | TRIM |
| `review_score` | INTEGER | Converted from text |
| `review_comment_title` | TEXT | Trim spaces and line breaks; no visible text becomes NULL |
| `review_comment_message` | TEXT | Same rule as the title |
| `review_creation_date` | TIMESTAMP | Converted from text |
| `review_answer_timestamp` | TIMESTAMP | Converted from text |
| `is_review_shared_across_orders` | 0/1 | 1 if the `review_id` appears on more than one order (1,603 rows) |
| `is_review_before_purchase` | 0/1 | 1 if the creation date is earlier than the order's purchase timestamp (74 rows) |
 
### 8.2 `silver.load_order_reviews()`: builds the table
 
1. Stops with a clear message if `silver.silver_orders` is empty, because the purchase flag needs it.
2. Empties the Silver table, so each run is a full reload.
3. Reads Bronze (never changes it), cleans the text and converts the types.
4. Calculates the two flags.
5. Compares the Bronze and Silver row counts and stops with an error if they differ.
 
### 8.3 `silver.validate_order_reviews()`: checks the result
 
It compares 28 numbers with this report and prints PASS or FAIL for each. It stops with an error if any check fails.
 
| Group | Checks |
|---|---|
| Rows and keys | Row count equals Bronze; total 99,224; distinct pairs 99,224; distinct `review_id` 98,410; distinct `order_id` 98,673; no NULL keys |
| Score | No NULL; min 1; max 5; the count for each score from 1 to 5 |
| Dates | No NULL; earliest and latest creation date; earliest and latest answer timestamp; no answer before creation |
| Comments | 40,950 messages and 11,566 titles with text; 58,274 NULL messages and 87,658 NULL titles |
| Flags | Shared review 1,603; before purchase 74 |
| Relationships | No review without a Silver order; 768 Silver orders without a review |
 
The expected NULL counts after cleaning (58,274 and 87,658) are the Bronze NULLs plus the whitespace-only values (58,247 + 27 and 87,656 + 2). The expected numbers fit the current Olist extract only.
 
### 8.4 How to run it
 
```sql
CALL silver.load_orders();
CALL silver.load_order_reviews();
CALL silver.validate_order_reviews();
```
 
The PASS and FAIL lines appear in the Messages tab of your SQL tool, not in the results grid.
 
## 9. Limits of this analysis
 
- Every explanation marked "hypothesis" is a possibility, not a fact.
- The 74 reviews before purchase were not split into same-day and earlier-day cases.
- The phone-number count is an upper estimate.
- The comments were checked for format and encoding, not for meaning or language.
 
## 10. Summary
 
| Column | Status | Silver handling |
|---|---|---|
| `review_id` | Closed | Part of the primary key, `is_review_shared_across_orders` |
| `order_id` | Closed | Part of the primary key |
| `review_score` | Closed | INTEGER |
| `review_comment_title` | Closed | Trimmed, empty becomes NULL |
| `review_comment_message` | Closed | Trimmed, empty becomes NULL |
| `review_creation_date` | Closed (flagged) | TIMESTAMP, `is_review_before_purchase` |
| `review_answer_timestamp` | Closed | TIMESTAMP |
 
`bronze.order_reviews` is understood and documented. Bronze stays untouched, and Silver standardises the types and text and flags the 1,603 shared-review rows and the 74 reviews dated before purchase.
 