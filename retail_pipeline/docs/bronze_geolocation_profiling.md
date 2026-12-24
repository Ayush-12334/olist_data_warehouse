# Olist `bronze.geolocation`: Data Profiling Report
 
| | |
|---|---|
| **Table** | `bronze.geolocation` (PostgreSQL, columns profiled as TEXT) |
| **Rows** | 1,000,163 |
| **Grain** | One location point. Zip prefix is not unique. |
 
## 1. Summary
 
The table links zip prefixes to coordinates, city and state. Zip, coordinate and state formats are clean. City names are inconsistent, and some coordinates appear to fall outside Brazil.
 
## 2. Column checks
 
| Column | Result |
|---|---|
| `geolocation_zip_code_prefix` | 0 NULL / empty / padded, all 5 digits, 19,015 distinct |
| `geolocation_lat` | 0 NULL / empty / padded / non-numeric / zero, range -36.6054 to 45.0659, up to 20 decimals |
| `geolocation_lng` | 0 NULL / empty / padded / non-numeric / zero, range -101.4668 to 121.1054, up to 16 decimals |
| `geolocation_city` | 0 NULL / empty, all lowercase, 8,011 distinct raw values, length 2 to 38 |
| `geolocation_state` | 0 NULL / empty / padded, all 2 uppercase letters, 27 distinct |
 
## 3. Findings to review
 
1. **Coordinates outside Brazil.** All values are valid on Earth, but the minimum and maximum lie well outside Brazil. 31 rows fall outside the box. They are flagged and excluded from the zip lookup.
2. **Accents.** 73,437 rows have accented city names, so one city is spelled in two ways (`sao paulo` 135,800 and `são paulo` 24,918).
3. **Spacing.** 1 city has leading or trailing spaces and 11 rows have double spaces.
4. **Unusual characters.** Examples: HTML or URL encoding (`florian&oacute;polis`, `d%26apos%3b`), broken characters (`sa£o paulo`, `maceia³`), a placeholder (`* cidade`), and state or country text inside the city.
5. **Shared city names.** 304 cleaned city names appear in more than one state. This can be legitimate, so join on city and state together, never city alone.
6. **Suspicious city names.** 31 rows are flagged.
7. **Identical rows.** 261,831 extra copies (26.18% of rows). They are kept.
8. **Zips with several states.** 8 prefixes. The lookup takes the most common state.
 
## 4. Silver run result
 
All 13 checks passed. 1,000,163 rows loaded. The zip lookup has 19,011 rows; 4 of the 19,015 prefixes have no point inside the box.
 
Not yet checked: customer and seller zip prefixes missing from the lookup.
 
## 5. Silver design
 
**`silver.silver_geolocation`** keeps every row. City is trimmed, lowercased, unaccented and has repeated spaces collapsed.
 
| Flag | Meaning |
|---|---|
| `is_outside_brazil` | Point is outside latitude -34 to 5.5 or longitude -74 to -28.5 (an approximate box, so borderline points need review) |
| `is_city_suspicious` | Raw city has characters other than letters, spaces, `.`, `'`, `-` |
 
Encoded and broken names are flagged, not repaired.
 
**`silver.silver_geolocation_zip`** has one row per zip prefix for joins: median latitude and longitude, and the most common city and state. It uses only points inside the box, so a prefix with no such point is absent.
 
## 6. Validation
 
13 checks: row count, total rows, distinct zips and states, no NULL or empty values, 5-digit zips, state format and valid state codes, lowercase city, no accents, no double spaces, and one lookup row per zip. Four further counts are printed as INFO.
 
## 7. Run order
 
```sql
CALL silver.load_geolocation();
CALL silver.validate_geolocation();
```
 