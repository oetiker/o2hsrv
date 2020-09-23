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
sub trackTokDump ($self) {
    $self->openapi->valid_input or return;
    my $tag = $self->param('tag');
    my $ev = $self->app->evntId;
    my $tracks = $self->db->query(<<SQL_END,$tag,$ev)->hashes->to_array;
SELECT track.*
FROM track JOIN tracktok ON track_tracktok = tracktok_id
WHERE tracktok_tag = ? AND track_evnt = CAST(? AS INTEGER)
ORDER BY track_duration_s
SQL_END
    my $prev;
    for my $row (@$tracks){
        if ($prev) {
            my $step = $row->{step} =$row->{track_distance_m} 
            - $prev->{track_distance_m};
            $row->{speed} = gmtime((
                $row->{track_duration_s} 
                - $prev->{track_duration_s}) / 
                $step * 1000)->strftime('%M\'%S"')
                if $step > 0;
        }
        $row->{duration} = gmtime($row->{track_duration_s})->strftime("%H:%M");
        $row->{start} = localtime($row->{track_start_ts})->strftime("%d.%m.%Y %H:%M:%S");
        $prev = $row;
    }
    $self->stash(
        tracks => $tracks,
        tag => $tag,
    );
    return  $self->render(
        status=>200,
        template => 'trackTokDump',
    );
}

sub partList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my @cols = qw(part_id part_given part_family part_email part_publish part_mailinglist part_enroller);
    my $cols = join(",",@cols);
    my $data = $db->query(<<SQL_END,$ev)->hashes->to_array;
SELECT $cols from part where part_evnt = ? order by part_id;
SQL_END
    my $all = '';
    for my $row (@$data){
       if (not $all) {
         $all = join("\t", @cols)."\n";
       }
       $all .= join("\t", map {$row->{$_}//""} @cols)."\n";
    }
    $c->res->headers->header('Content-Type','text/plain; charset=utf-8');
    $c->render(text => $all);
}

my %webResultsCache;
sub webResults ($c) {
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webResultsCache{ts}//0 + 60 > time) {
        return $c->render(openapi=>$webResultsCache{data})
    };

    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
    my $now = time;
    $webResultsCache{ts} = $now;
    $c->render(openapi => $webResultsCache{data} = {
        results => $db->query(<<SQL_END,$now,$ev,$ev)->hashes->to_array,
SELECT part_given || ' ' || 
       part_family AS name,
       grop_name AS grop,
       printf('%.1f',COALESCE(part_distance_km,distance / 1000.0)) AS dist,
       printf('%.2f',COALESCE(spon_fix,0) +
        COALESCE(spon_pkm,0) * COALESCE(part_distance_km,distance / 1000.0)) AS chf,
        CASE WHEN part_distance_km >= 0 
            THEN 0 
            ELSE track_start_ts + duration + 300 > CAST(? AS integer) 
        END AS active,
       CASE WHEN part_distance_km  >= 0  
            THEN strftime('%M''%S"', 2*3600 / part_distance_km,'unixepoch') 
            ELSE strftime('%M''%S"', 
                CASE 
                  WHEN 1000 * duration / distance < 3600 
                  THEN 1000 * duration / distance 
                  ELSE NULL 
                END,'unixepoch')
        END AS speed,
       CASE WHEN part_distance_km  >= 0  
            THEN 'SD' 
            ELSE strftime('%d.%m %H:%M',track_start_ts,
            'unixepoch','localtime') 
        END AS start,
       CASE WHEN part_distance_km  >= 0  
            THEN '02:00h'
            ELSE strftime('%H:%Mh',t.duration,'unixepoch') 
        END AS duration,
        '${bu}' || part_id AS link 
FROM part
LEFT JOIN grop ON part_grop = grop_id
LEFT JOIN  (SELECT DISTINCT a.track_tracktok, 
        a.track_duration_s AS duration, 
        a.track_distance_m AS distance,
        a.track_start_ts
       FROM track AS a
       LEFT JOIN track AS b
            ON a.track_tracktok = b.track_tracktok
            AND a.track_distance_m + a.track_duration_s / 10000.0 < 1.0*b.track_distance_m + b.track_duration_s / 10000.0
       WHERE b.track_tracktok IS NULL
    ) AS t ON part_tracktok = t.track_tracktok
LEFT JOIN (SELECT spon_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm
    FROM spon
    WHERE spon_confirmed_ts IS NOT NULL
    GROUP by spon_part) AS x ON x.spon_part = part_id
WHERE part_evnt = CAST(? AS INTEGER) 
AND part_publish 
AND CAST(dist AS REAL) > 0.1
ORDER BY CAST(dist AS REAL) DESC
SQL_END
    })
}

my %webDataCache;
sub webData ($c) {
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webDataCache{ts}//0 + 60 > time) {
        return $c->render(openapi=>$webDataCache{data})
    }
    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
    my $now = time;
    $webDataCache{ts} = $now;
    $c->render(openapi=>$webDataCache{data}={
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
    SUM(CASE WHEN COALESCE(
            part_distance_km,
            track_distance_km
        ) IS NULL THEN 0 ELSE 1 END) AS completed,
    SUM(spon_fix) AS fix,
    SUM(spon_pkm) AS pkm,
    printf('%.0f',SUM(
        COALESCE(
            part_distance_km,
            track_distance_km
        )
    )) AS totalkm,
    printf('%.0f',SUM(
        COALESCE(
            part_distance_km,
            track_distance_km
        ) * COALESCE(spon_pkm,0.0) 
        + COALESCE(spon_fix,0.0)
    )) AS totalchf
FROM part
LEFT JOIN (SELECT spon_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm
    FROM spon
    WHERE spon_confirmed_ts IS NOT NULL
    GROUP by spon_part) AS x ON spon_part = part_id
LEFT JOIN  (SELECT track_tracktok, 
        MAX(track_distance_m)/1000.0 as track_distance_km
        FROM track
        GROUP by track_tracktok
    ) AS t ON part_tracktok = track_tracktok
WHERE part_evnt = ? 
SQL_END
    });
}


1;