select sum(pkm_chf),sum(fix_chf + pkm_chf * distance_km) FROM (
SELECT distinct b.*,
    COALESCE(1.0*b.spon_pkm,0.0) AS pkm_chf,
    COALESCE(1.0*b.spon_fix,0.0) AS fix_chf,
    partview_distance_km AS distance_km,
    part_given || ' ' || part_family AS part_name,
    part_id,
    grop_name,
    evnt_name,
    evnt_url
FROM spon AS a 
    JOIN spon AS b
        ON a.spon_name = b.spon_name
        AND a.spon_email = b.spon_email
        AND (
            a.spon_postaladdress = b.spon_postaladdress
            OR
            ( a.spon_postaladdress IS NULL
                AND
                b.spon_postaladdress IS NULL )
        )
        AND (
                (b.spon_invo is NULL AND a.spon_invo IS NULL)
                OR (b.spon_invo = a.spon_invo)
        )
        AND b.spon_confirmed_ts > 0
    JOIN partview ON b.spon_part = part_id
        AND partview_distance_km = 0
    JOIN evnt ON part_evnt = evnt_id 
        AND evnt_id = 1
);