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
    my $shirts = $c->db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT COUNT(*) AS count,
    shirt_name AS model
FROM part
JOIN shirt ON part_shirt = shirt_id
WHERE part_evnt = ? AND part_cancellation_ts is NULL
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
    my $shirts = $c->db->query(<<"SQL_END",$ev)->hashes->to_array;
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
WHERE pp.part_evnt = ? AND pp.part_cancellation_ts is NULL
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
    my $tracks = $self->db->query(<<"SQL_END",$tag,$ev)->hashes->to_array;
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
    my @cols = qw(part_id part_given part_family part_email part_publish part_create_ts part_mailinglist part_enroller partview_distance_km partview_spon_chf);
    my $cols = join(",",@cols);
    my $data = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT part_id, part_given, part_family, part_email, part_publish, strftime('%Y-%m-%d %H:%M:%S',part_create_ts,'unixepoch') AS part_create_ts, part_mailinglist, part_enroller, partview_distance_km, partview_spon_chf from partview where part_evnt = ? order by part_id;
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

sub sponList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my @cols = qw(spon_invo spon_name spon_postaladdress spon_email spon_mailinglist invo_create_ts invo_amount camt54_amount camt54_booking_ts);
    my $cols = join(",",@cols);
    my $data = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT distinct $cols 
   from spon
   join part on spon_part = part_id
   left join invo on invo_id = spon_invo
   left join camt54 on camt54_invo = spon_invo
   where part_evnt = ? AND part_cancellation_ts is NULL order by spon_invo;
SQL_END
    for my $row (@$data) {
       for my $key (%$row) {
           if ($key =~ /_ts$/) {
               $row->{$key} = localtime($row->{$key})->strftime("%Y-%m-%d") if $row->{$key};
           }
           $row->{$key} =~ s/\r?\n/\\n/g;
       }
    }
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

sub gropList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my @cols = qw(name contact iban address expected received);
    my $cols = join(",",@cols);
    my $data = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT distinct $cols 
    grop_name AS name,
    gb.part_first || ' ' || gb.part_last || ' <' || gb.part_email || '>' AS contact,
    grop_act_iban AS iban,
    grop_act_address AS address,
    CASE WHEN grop_money THEN printf('%.0f',expected_chf) ELSE NULL END AS expected,
    CASE WHEN grop_money THEN printf('%.0f',received_chf) ELSE NULL END AS received,
FROM
    grop
JOIN part AS gb ON grop_boss = gb.part_id
JOIN (SELECT
        SUM(partview_spon_chf) * ( evnt.evnt_grop_percentage / 100.0) AS  expected_chf,
        SUM(sponview_received_chf) * ( evnt.evnt_grop_percentage / 100.0) AS received_chf
    FROM partview JOIN evnt ON part_evnt = evnt_id
    WHERE part_evnt = ?
    GROUP BY part_grop
) AS x ON x.part_grop = grop_id
WHERE parts > 1 AND gb.part_cancellation_ts is NULL
ORDER BY grop_name
SQL_END
    for my $row (@$data) {
       for my $key (%$row) {
           next unless $key =~ /_ts$/;
           $row->{$key} = localtime($row->{$key})->strftime("%Y-%m-%d") if $row->{$key};
       }
    }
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

my %webResultsCache = ( ts => 0);
sub webResults ($c) {
    my $now = time;
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webResultsCache{ts} + 60 > $now) {
        return $c->render(openapi=>$webResultsCache{data})
    };

    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
   
    $webResultsCache{ts} = $now;
    $c->render(openapi => $webResultsCache{data} = {
        results => $db->query(<<"SQL_END",$now,$ev)->hashes->to_array,
SELECT part_given || ' ' || part_family AS name,
       grop_name AS grop,
       printf('%.1f',partview_distance_km) AS dist,
       printf('%.2f',partview_spon_chf) AS chf,
       printf('%.2f',sponview_received_chf) AS rcchf,
       CASE WHEN track_start_ts + track_duration_s + 300 > CAST(? AS integer)
            THEN true ELSE false END AS active,
       CASE WHEN part_distance_km  > 0
            THEN strftime('%M''%S"', evnt_duration_s / part_distance_km,'unixepoch')
            ELSE strftime('%M''%S"', trackview_speed,'unixepoch')
       END AS speed,
       CASE WHEN part_distance_km  > 0
            THEN 'SD'
            ELSE strftime('%d.%m %H:%M',track_start_ts,
            'unixepoch','localtime')
       END AS start,
       CASE WHEN part_distance_km  > 0
            THEN strftime('%H:%Mh',evnt_duration_s,'unixepoch')
            ELSE strftime('%H:%Mh',track_duration_s,'unixepoch')
        END AS duration,
        transport_name AS transport,
        '${bu}' || part_id AS link
FROM partview
JOIN evnt ON part_evnt = evnt_id
LEFT JOIN transport ON part_transport = transport_id
LEFT JOIN trackview ON part_tracktok = track_tracktok AND part_evnt = track_evnt
WHERE part_evnt = CAST(? AS INTEGER)
AND part_publish
AND CAST(dist AS REAL) > 0.1
ORDER BY CAST(dist AS REAL) DESC
SQL_END
    })
}

my %webDataCache = ( ts => 0);
sub webData ($c) {
    my $now = time;
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webDataCache{ts} + 60 > $now) {
        return $c->render(openapi=>$webDataCache{data})
    }
    my $ev = $c->app->evntId;
    my $bu = $c->app->config->cfgHash->{BACKEND}{base_url}.'/';
    my $db = $c->db;
    $webDataCache{ts} = $now;
    $c->render(openapi=>$webDataCache{data}={
        part => $db->query(<<"SQL_END",$ev)->hashes->to_array,
SELECT
    part_given AS given,
    part_family AS family,
    grop_name AS grop,
    CASE WHEN spon_pkm > 0 THEN spon_pkm ELSE NULL END AS pkm,
    CASE WHEN spon_fix > 0 THEN spon_fix ELSE NULL END AS fix,
    '${bu}' || part_id AS link,
    CASE WHEN spon_pkm > 0 OR spon_fix > 0 THEN true ELSE false END AS spon_ok,
    transport_id as transport_id,
    transport_desc as transport_desc,
    transport_name as transport_name
FROM partview LEFT JOIN transport ON part_transport = transport_id
WHERE
    part_publish = 1
    AND part_evnt = ?
ORDER BY part_family, part_given;
SQL_END
        grop => $db->query(<<"SQL_END",$ev)->hashes->to_array,
SELECT
    grop_name AS name,
    grop_project AS project,
    grop_money AS money,
    CASE WHEN spon_pkm > 0 THEN spon_pkm ELSE NULL END AS pkm,
    CASE WHEN spon_fix > 0 THEN spon_fix ELSE NULL END AS fix,
    CASE WHEN grop_money THEN printf('%.0f',expected_chf) ELSE NULL END AS expected_chf,
    CASE WHEN grop_money THEN printf('%.0f',received_chf) ELSE NULL END AS received_chf,
    printf('%.0f',distance_km) AS distance_km,
    parts,
    pub_part
FROM
    grop
JOIN (SELECT
        part_grop,
        COUNT(*) AS parts,
        CASE WHEN SUM(CASE WHEN part_publish THEN 1 ELSE 0 END) > 0 THEN 'yes' ELSE NULL END AS pub_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm,
        SUM(partview_spon_chf) * ( evnt.evnt_grop_percentage / 100.0) AS  expected_chf,
        SUM(partview_distance_km) AS distance_km,
        SUM(sponview_received_chf) * ( evnt.evnt_grop_percentage / 100.0) AS received_chf
    FROM partview JOIN evnt ON part_evnt = evnt_id
    WHERE part_evnt = ?
    GROUP BY part_grop
) AS x ON x.part_grop = grop_id
WHERE parts >= 1
ORDER BY grop_name
SQL_END
        transport => $db->query(<<"SQL_END",$ev,$ev)->hashes->to_array,
SELECT transport_id AS id, transport_name AS name, transport_desc AS desc, inuse
FROM transport 
 LEFT JOIN (SELECT part_transport, COUNT(*) AS inuse FROM part WHERE part_evnt = ? GROUP BY part_transport)
  ON transport_id = part_transport
WHERE transport_evnt = ? AND transport_order < 999
ORDER BY transport_order
SQL_END
        meta => $db->query(<<"SQL_END",$ev)->hash,
SELECT
    COUNT(*) AS parts,
    SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) AS completed,
    SUM(spon_fix) AS fix,
    SUM(spon_pkm) AS pkm,
    printf('%.0f',SUM(partview_distance_km)) AS totalkm,
    printf('%.0f',SUM(partview_spon_chf)) AS totalchf,
    printf('%.0f',SUM(sponview_received_chf)) AS rctotalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN evnt_grop_percentage/100.0*partview_spon_chf ELSE 0 END)) AS totalgropchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*partview_spon_chf ELSE partview_spon_chf END * evnt_localproject_percentage/100.0)) AS totallocalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*partview_spon_chf ELSE partview_spon_chf END * (1.0-evnt_localproject_percentage/100.0))) AS totalintlchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN evnt_grop_percentage/100.0*sponview_received_chf ELSE 0 END)) AS rctotalgropchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*sponview_received_chf ELSE partview_spon_chf END * evnt_localproject_percentage/100.0)) AS rctotallocalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*sponview_received_chf ELSE partview_spon_chf END * (1.0-evnt_localproject_percentage/100.0))) AS rctotalintlchf
FROM partview
JOIN evnt ON part_evnt = evnt_id
WHERE part_evnt = ?
SQL_END
    });
}


1;
