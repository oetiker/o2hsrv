package O2hSrv::Controller::Report;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper b64_encode sha1_bytes);
#use O2hSrv::GuiPlugin::SponsorForm;
use Time::Piece;

sub db ($c) {
    $c->app->database->sql->db;
}

sub shirtList ($c) {
    my $ev = $c->app->evntId;
    my $shirts = $c->db->query(<<SQL_END,$ev)->hashes->to_array;
SELECT COUNT(*) AS count,
    shirt_name AS model
FROM part
JOIN shirt ON part_shirt = shirt_id
WHERE part_evnt = ?
GROUP BY part_shirt
ORDER BY shirt_id
SQL_END
    $c->stash(
        shirts => $shirts,
        now => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return  $c->render(
        status=>200,
        template => 'shirtList',
    );
}

sub shirtListPlus ($c) {
    my $ev = $c->app->evntId;
    my $shirts = $c->db->query(<<SQL_END,$ev)->hashes->to_array;
SELECT pp.part_id,
       pp.part_given,
       pp.part_family,
       pp.part_email,
       pp.part_shirt_address,
       pe.part_email AS enroller_email,
       pe.part_given AS enroller_given,
       pe.part_family AS enroller_family,
       shirt.*,
       camt54.*,
       invo.*
       FROM part AS pp
       JOIN shirt ON pp.part_shirt = shirt_id
       LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
       LEFT JOIN camt54 ON camt54_invo = pp.part_invo
       LEFT JOIN invo ON invo_id = pp.part_invo
WHERE pp.part_evnt = ?
ORDER BY pp.part_family, pp.part_given
SQL_END
    for my $row (@$shirts){
     for my $key (keys %$row){
      next unless $key =~ /_ts$/;
      $row->{$key} = localtime($row->{$key})->strftime("%Y-%m-%d %H:%M") if $row->{$key};
     }
    }
    $c->stash(
        shirts => $shirts,
        now => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return  $c->render(
        status=>200,
        template => 'shirtListPlus',
    );
}

sub webResults ($c) {
    $c->openapi->cors_exchange->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
    my $now = time;
    $c->render(openapi=>{
        results => $db->query(<<SQL_END,$now,$ev,$ev)->hashes->to_array,
SELECT part_given || ' ' || 
       part_family AS name,
       grop_name AS grop,
       printf('%.1f',distance / 1000.0) AS dist,
       printf('%.1f',spon_fix +
       spon_pkm * distance / 1000) AS chf,
       track_start_ts + duration + 300 > CAST(? AS integer) AS active,
       strftime('%M''%S"', 1000 * duration / distance,'unixepoch') AS speed,
       strftime('%d.%m %H:%M',track_start_ts,
            'unixepoch','localtime') AS start,
       strftime('%H:%Mh',t.duration,'unixepoch') AS duration 
FROM part
LEFT JOIN grop ON part_grop = grop_id
JOIN  (SELECT a.track_tracktok, 
        a.track_duration_s AS duration, 
        a.track_distance_m AS distance,
        a.track_start_ts
       FROM track AS a
       LEFT JOIN track AS b
            ON a.track_tracktok = b.track_tracktok
            AND a.track_distance_m < b.track_distance_m
       WHERE b.track_tracktok IS NULL
    ) AS t ON part_tracktok = t.track_tracktok
LEFT JOIN (SELECT spon_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm
    FROM spon
    WHERE spon_confirmed_ts IS NOT NULL
    GROUP by spon_part) AS x ON x.spon_part = part_id
WHERE part_evnt = CAST(? AS INTEGER) AND part_publish AND CAST(dist AS REAL) > 0.1
ORDER BY distance DESC
SQL_END
    })
}

sub webData ($c) {
    $c->openapi->cors_exchange->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
    my $now = time;
    $c->render(openapi=>{
        part => $db->query(<<SQL_END,$ev)->hashes->to_array,
SELECT 
    part_given AS given,
    part_family AS family,
    grop_name AS grop,
    CASE WHEN spon_pkm > 0 THEN spon_pkm ELSE NULL END AS pkm,
    CASE WHEN spon_fix > 0 THEN spon_fix ELSE NULL END AS fix,
    '${bu}' || part_id AS link
FROM part
LEFT JOIN grop ON part_grop = grop_id
LEFT JOIN (SELECT 
    spon_part,
    SUM(spon_pkm) AS spon_pkm,
    SUM(spon_fix) AS spon_fix
FROM spon
WHERE spon_confirmed_ts IS NOT NULL
GROUP BY spon_part ) AS x ON spon_part = part_id
WHERE
    part_publish = 1
    AND part_evnt = ?
ORDER BY part_family, part_given;
SQL_END
        grop => $db->query(<<SQL_END,$ev)->hashes->to_array,
SELECT
    grop_name AS name,
    grop_project AS project,
    grop_money AS money,
    CASE WHEN spon_pkm > 0 THEN spon_pkm ELSE NULL END AS pkm,
    CASE WHEN spon_fix > 0 THEN spon_fix ELSE NULL END AS fix,
    parts
FROM
    grop
JOIN (SELECT 
        part_grop,
        COUNT(*) AS parts,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm
    FROM part
    LEFT JOIN ( SELECT spon_part,
            sum(spon_fix) AS spon_fix,
            sum(spon_pkm) AS spon_pkm
        FROM spon
        WHERE spon_confirmed_ts IS NOT NULL
        GROUP BY spon_part ) ON spon_part = part_id
    WHERE part_evnt = ?
    GROUP BY part_grop
) AS x ON x.part_grop = grop_id
WHERE parts > 1;
SQL_END
        meta => $db->query(<<SQL_END,$ev)->hash,
SELECT
    COUNT(*) AS parts,
    SUM(spon_fix) AS fix,
    SUM(spon_pkm) AS pkm
FROM part
LEFT JOIN (SELECT spon_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm
    FROM spon
    WHERE spon_confirmed_ts IS NOT NULL
    GROUP by spon_part) AS x ON spon_part = part_id
WHERE part_evnt = ?
SQL_END
    });
}


1;