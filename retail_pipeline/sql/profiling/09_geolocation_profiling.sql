SELECT  *
FROM bronze.geolocation 

SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (WHERE geolocation_zip_code_prefix IS NULL) AS null_rows,
	COUNT(*) FILTER (WHERE geolocation_zip_code_prefix = '') AS empty_rows,
	COUNT(*) FILTER (WHERE geolocation_zip_code_prefix <> TRIM(geolocation_zip_code_prefix)) AS leading_trailing_spaces,
	COUNT(*) FILTER (WHERE TRIM(geolocation_zip_code_prefix) = ''AND geolocation_zip_code_prefix IS NOT NULL) AS whitespace_only_rows

FROM bronze.geolocation;
--1000163	0	0	0	0

SELECT
    COUNT(*) FILTER (WHERE geolocation_zip_code_prefix !~ '^[0-9]{5}$') AS invalid_format,
	COUNT(*) FILTER (WHERE geolocation_zip_code_prefix ~ '^[0-9]{5}$') AS valid_format
FROM bronze.geolocation;
--0	1000163


SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT geolocation_zip_code_prefix) AS distinct_prefixes,
    COUNT(*) - COUNT(DISTINCT geolocation_zip_code_prefix) AS additional_occurrences
FROM bronze.geolocation;


---1000163	19015	981148
SELECT
    geolocation_zip_code_prefix,
    COUNT(*) AS occurrence_count
FROM bronze.geolocation
GROUP BY geolocation_zip_code_prefix
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC
LIMIT 20;

/*
"24220"	1146
"24230"	1102
"38400"	965
"35500"	907
"11680"	879
"22631"	832
"30140"	810
"11740"	788
"38408"	773
"28970"	743
"36400"	733
"39400"	724
"37701"	714
"35162"	713
"35900"	709
"37200"	696
"88330"	694
"22790"	687
"35700"	678
"36570"	667
*/
SELECT
    geolocation_zip_code_prefix
FROM bronze.geolocation
WHERE geolocation_zip_code_prefix ~ '[[:space:]]';


SELECT
    COUNT(*) AS total_rows,
	COUNT(*) FILTER (WHERE geolocation_lat IS NULL) AS lat_null,
	COUNT(*) FILTER (WHERE geolocation_lat = '') AS lat_empty,
	COUNT(*) FILTER (WHERE geolocation_lat <> TRIM(geolocation_lat)) AS lat_spaces,
	COUNT(*) FILTER (WHERE geolocation_lng IS NULL) AS lng_null,
	COUNT(*) FILTER (WHERE geolocation_lng = '') AS lng_empty,
	COUNT(*) FILTER (WHERE geolocation_lng <> TRIM(geolocation_lng)) AS lng_spaces

FROM bronze.geolocation;
--1000163	0	0	0	0	0	0
SELECT
    COUNT(*) FILTER (WHERE TRIM(geolocation_lat) !~ '^-?[0-9]+(\.[0-9]+)?$'AND geolocation_lat IS NOT NULL) AS invalid_lat,
    COUNT(*) FILTER (WHERE TRIM(geolocation_lng) !~ '^-?[0-9]+(\.[0-9]+)?$' AND geolocation_lng IS NOT NULL) AS invalid_lng
FROM bronze.geolocation;
--0	0


SELECT
    MIN(geolocation_lat::NUMERIC) AS min_lat,
    MAX(geolocation_lat::NUMERIC) AS max_lat,
    ROUND(AVG(geolocation_lat::NUMERIC), 6) AS avg_lat,

    MIN(geolocation_lng::NUMERIC) AS min_lng,
    MAX(geolocation_lng::NUMERIC) AS max_lng,
    ROUND(AVG(geolocation_lng::NUMERIC), 6) AS avg_lng

FROM bronze.geolocation
WHERE TRIM(geolocation_lat) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(geolocation_lng) ~ '^-?[0-9]+(\.[0-9]+)?$';
---36.6053744107061	45.06593318269697	-21.176153	-101.46676644931476	121.10539381057764	-46.390541

SELECT
    COUNT(*) FILTER (WHERE geolocation_lat::NUMERIC NOT BETWEEN -90 AND 90) AS invalid_lat_range,
	COUNT(*) FILTER (WHERE geolocation_lng::NUMERIC NOT BETWEEN -180 AND 180) AS invalid_lng_range

FROM bronze.geolocation
WHERE TRIM(geolocation_lat) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(geolocation_lng) ~ '^-?[0-9]+(\.[0-9]+)?$';
--0	0

SELECT
    COUNT(*) FILTER (WHERE geolocation_lat::NUMERIC = 0) AS zero_lat,
	COUNT(*) FILTER (WHERE geolocation_lng::NUMERIC = 0) AS zero_lng,
	COUNT(*) FILTER (WHERE geolocation_lat::NUMERIC = 0 AND geolocation_lng::NUMERIC = 0) AS both_zero

FROM bronze.geolocation
WHERE TRIM(geolocation_lat) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(geolocation_lng) ~ '^-?[0-9]+(\.[0-9]+)?$';

--0	0	0


SELECT
    geolocation_lat,
    geolocation_lng,
    COUNT(*) AS occurrence_count
FROM bronze.geolocation
GROUP BY
    geolocation_lat,
    geolocation_lng
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC;




SELECT
    MAX(
        LENGTH(SPLIT_PART(geolocation_lat, '.', 2))
    ) AS max_lat_decimal_places,

    MAX(
        LENGTH(SPLIT_PART(geolocation_lng, '.', 2))
    ) AS max_lng_decimal_places

FROM bronze.geolocation
WHERE TRIM(geolocation_lat) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(geolocation_lng) ~ '^-?[0-9]+(\.[0-9]+)?$';


  --20	16


CREATE EXTENSION IF NOT EXISTS unaccent;

SELECT
    
    COUNT(*) FILTER ( WHERE geolocation_city = unaccent(geolocation_city)) AS city_without_accent
FROM bronze.geolocation


SELECT
    COUNT(*) AS total_rows,
	COUNT(*) FILTER (WHERE geolocation_city IS NULL) AS null_rows,
	COUNT(*) FILTER (WHERE geolocation_city = '') AS empty_rows,
	COUNT(*) FILTER (WHERE geolocation_city <> TRIM(geolocation_city)) AS leading_trailing_spaces,
	COUNT(*) FILTER (WHERE TRIM(geolocation_city) = '' AND geolocation_city IS NOT NULL) AS whitespace_only,
	COUNT(*) FILTER (WHERE geolocation_city ~ '[[:space:]]{2,}') AS multiple_consecutive_spaces

FROM bronze.geolocation;
---1000163	0	0	1	0	11


SELECT 
	geolocation_city
FROM bronze.geolocation
WHERE geolocation_city ~ '[[:space:]]{2,}'

/*
IN total 11 rows affected
"diamante d  oeste"
"diamante d  oeste"
"barra de  santo antônio"
"rancho alegre d  oeste"
"pau d  arco"
"itapejara d  oeste"
"itapejara d  oeste"
"itapejara d  oeste"
"itapejara d  oeste"
"itapejara d  oeste"
"itapejara d  oeste"
*/

SELECT
    COUNT(*) FILTER (WHERE geolocation_city = UPPER(geolocation_city)) AS uppercase_rows,
	COUNT(*) FILTER (WHERE geolocation_city = LOWER(geolocation_city)) AS lowercase_rows,
	COUNT(*) FILTER (WHERE geolocation_city <> INITCAP(TRIM(geolocation_city))) AS not_initcap_rows

FROM bronze.geolocation
WHERE geolocation_city IS NOT NULL
  AND TRIM(geolocation_city) <> '';

-- 0	1000163	1000163

SELECT
    COUNT(*) AS total_non_null_cities,
	COUNT(*) FILTER (WHERE geolocation_city <> unaccent(geolocation_city)) AS accented_city_rows
FROM bronze.geolocation
WHERE geolocation_city IS NOT NULL;
---1000163	73437

SELECT DISTINCT
    geolocation_city,
    unaccent(geolocation_city) AS normalized_city
FROM bronze.geolocation
WHERE geolocation_city <> unaccent(geolocation_city)
ORDER BY geolocation_city;
---2081 rows affected


SELECT
    geolocation_city
FROM bronze.geolocation
WHERE geolocation_city !~ '^[[:alpha:] .''-]+$'
  AND geolocation_city IS NOT NULL;

/*
"sa£o paulo"
"são joão do pau d%26apos%3balho"
"tamoios (cabo frio)"
"quilometro 14 do mutum"
"quilometro 14 do mutum"
"riacho fundo 2"
"lambari d%26apos%3boeste"
"* cidade"
"colônia z-3"
"colônia z-3"
"colonia z-3"
"jacaré (cabreúva)"
"´teresopolis"
"penedo (itatiaia)"
"bacaxa (saquarema) - distrito"
"praia grande (fundão) - distrito"
"antunes (igaratinga)"
"monte gordo (camacari) - distrito"
"campo alegre de lourdes, bahia, brasil"
"maceia³"
"4o. centenario"
"florian&oacute;polis"
"jacare (cabreuva)"
"santa bárbara d`oeste"
"rio de janeiro, rio de janeiro, brasil"
"california da barra (barra do pirai)"
"realeza (manhuacu)"
"itabatan (mucuri)"
"itabatan (mucuri)"
"4º centenario"
"4º centenario"
 */


SELECT
    COUNT(*) AS total_rows,
	COUNT(DISTINCT geolocation_city) AS distinct_cities,
	COUNT(*) - COUNT(DISTINCT geolocation_city) AS additional_occurrences

FROM bronze.geolocation;
--1000163	8011	992152


SELECT
    geolocation_city,
    COUNT(*) AS occurrence_count
FROM bronze.geolocation
GROUP BY geolocation_city
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC
LIMIT 30;
/*
"sao paulo"	135800
"rio de janeiro"	62151
"belo horizonte"	27805
"são paulo"	24918
"curitiba"	16593
"porto alegre"	13521
"salvador"	11865
"guarulhos"	11340
"brasilia"	10470
"sao bernardo do campo"	8112
"osasco"	7658
"santo andre"	6863
"niteroi"	6534
"recife"	6168
"goiania"	5661
"fortaleza"	5538
"campinas"	5479
"sorocaba"	5361
"santos"	5000
"barueri"	4971
"juiz de fora"	4679
"contagem"	4395
"campo grande"	4332
"ribeirao preto"	4187
"florianopolis"	4148
"nova iguacu"	4022
"mogi das cruzes"	3913
"belem"	3789
"sao jose dos campos"	3759
"sao goncalo"	3601

*/
SELECT
    LOWER(TRIM(unaccent(geolocation_city))) AS normalized_city,
	COUNT(*) AS occurrence_count

FROM bronze.geolocation
WHERE geolocation_city IS NOT NULL
GROUP BY normalized_city
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC;

--5541 ROWS AFFECTED

SELECT
    MIN(LENGTH(geolocation_city)) AS min_length,
    MAX(LENGTH(geolocation_city)) AS max_length,
    ROUND(AVG(LENGTH(geolocation_city)), 2) AS avg_length,

    MIN(LENGTH(TRIM(geolocation_city))) AS min_trimmed_length,
    MAX(LENGTH(TRIM(geolocation_city))) AS max_trimmed_length

FROM bronze.geolocation
WHERE geolocation_city IS NOT NULL;

--2	38	10.47	2	38



SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (WHERE geolocation_state IS NULL) AS null_rows,
    COUNT(*) FILTER (WHERE geolocation_state = '') AS empty_rows,
	COUNT(*) FILTER (WHERE geolocation_state <> TRIM(geolocation_state)) AS leading_trailing_spaces,
	COUNT(*) FILTER (WHERE TRIM(geolocation_state) = ''AND geolocation_state IS NOT NULL) AS whitespace_only
FROM bronze.geolocation;
--1000163	0	0	0	0

SELECT
    COUNT(*) FILTER (WHERE geolocation_state ~ '^[A-Z]{2}$') AS valid_format,
	COUNT(*) FILTER (WHERE geolocation_state !~ '^[A-Z]{2}$'AND geolocation_state IS NOT NULL) AS invalid_format
FROM bronze.geolocation;
--1000163	0	0	0	0

SELECT
    geolocation_state
FROM bronze.geolocation
WHERE UPPER(TRIM(geolocation_state)) !~ '^[A-Z]{2}$'
  AND geolocation_state IS NOT NULL;

  --zero affected
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT geolocation_state) AS distinct_states,
    COUNT(*) - COUNT(DISTINCT geolocation_state)
        AS additional_occurrences
FROM bronze.geolocation;
--1000163	27	1000136


SELECT
    geolocation_state,
    COUNT(*) AS occurrence_count
FROM bronze.geolocation
GROUP BY geolocation_state
ORDER BY occurrence_count DESC;

--27 rows affected
SELECT
    MIN(LENGTH(geolocation_state)) AS min_length,
    MAX(LENGTH(geolocation_state)) AS max_length,
    AVG(LENGTH(geolocation_state)) AS avg_length
FROM bronze.geolocation
WHERE geolocation_state IS NOT NULL;
-- 2	2	2.0000000000000000


SELECT
    geolocation_city,
    geolocation_state,
    COUNT(*) AS occurrence_count
FROM bronze.geolocation
GROUP BY geolocation_city,geolocation_state
ORDER BY occurrence_count DESC;
--8463 rows affected


SELECT
    LOWER(TRIM(unaccent(geolocation_city))) AS normalized_city,
    COUNT(DISTINCT geolocation_state) AS state_count
FROM bronze.geolocation
WHERE geolocation_city IS NOT NULL
GROUP BY normalized_city
HAVING COUNT(DISTINCT geolocation_state) > 1
ORDER BY state_count DESC;
--  result  304 row 




