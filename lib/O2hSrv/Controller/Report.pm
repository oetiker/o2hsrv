package O2hSrv::Controller::Report;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper b64_encode sha1_bytes);
#use O2hSrv::GuiPlugin::SponsorForm;
use Time::Piece;
use Text::CSV_XS qw(csv);
use O2hSrv::Model::Scard;
use O2hSrv::Model::ShirtLabel;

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

sub gropCat ($c) {
    my $ev = $c->app->evntId;
    my $grops = $c->db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT grop_name AS grop,
       gb.part_given || ' ' || gb.part_family || '<br/>' || gb.part_email AS boss, 
       SUM(parts) AS parts,
       GROUP_CONCAT(tp.transport,'<br/>') AS transport
FROM grop
JOIN part AS gb ON grop_boss = gb.part_id
JOIN evnt ON grop_evnt = evnt_id
JOIN ( 
     SELECT COUNT(part_id) || ' - ' || transport_name AS transport, 
            COUNT(part_id) AS parts, 
            part_grop
     FROM part JOIN transport ON part_transport = transport_id
     GROUP BY part_grop, part_transport
     ORDER BY transport_name )
     AS tp ON tp.part_grop = grop_id    
WHERE grop_evnt = ?
GROUP BY grop_id
ORDER BY grop_name;
SQL_END
    $c->stash(
        grops => $grops,
        now => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return  $c->render(
        status=>200,
        template => 'gropCat',
    );
}

sub shirtListPlus ($c) {
    my $ev = $c->app->evntId;
    my $shirts = $c->db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT pp.part_id,
       pp.part_snr,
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

sub findPart ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    my $db = $c->db;
    my @search = split /\s+/,$c->req->json->{search};
    $db->query('PRAGMA case_sensitive_like=OFF');
    my @query = [ part_evnt => $ev ];
    for my $s (@search){
        push @query, [
            part_snr => $s,
            part_given => { -like => '%'.$s.'%' },
            part_family => { -like => '%'.$s.'%'},
        ];
    }
    my $data = $db->select('partview',[
        [ part_snr => 'snr'],
        [ part_given => 'given'],
        [ part_family => 'family'],
        [ transport_name => 'transport'],
        [ \"printf('%.1f',partview_distance_km)" => 'km'],
        [ \"printf('%.1f',partview_spon_chf)" => 'chf'],
        [ spon_fix => 'fix'],
        [ spon_pkm => 'pkm'],
        [ grop_name => 'grop'],
        [ shirt_name =>'shirt'],
        [ \"printf('OFFEN: %.2f CHF',fee_invo - fee_paid)" => 'fee'],
        [ part_id => 'id'],
    ],{
        -and => \@query
    }, {
        order_by => 'snr',
        limit => 10,
    })->hashes->to_array;
    $c->render(openapi => $data);
}

sub partView ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    my $db = $c->db;
    my $order = $c->param('order');
    my $partview = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * ,shirt.*,
       evnt.*,
       CASE WHEN part_invo = part_finv THEN 0+iv.invo_amount
       ELSE COALESCE(0+iv.invo_amount,0) + COALESCE(0+if.invo_amount,0)
       END AS invo_amount,
       CASE WHEN part_invo = part_finv THEN 0+cv.camt54_amount
       ELSE COALESCE(0+cv.camt54_amount,0) + COALESCE(0+cf.camt54_amount,0)
       END AS camt54_amount
FROM partview
LEFT JOIN shirt ON part_shirt = shirt_id
LEFT JOIN ( SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
    FROM camt54 GROUP BY camt54_invo ) AS cv ON cv.camt54_invo = part_invo
LEFT JOIN ( SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
    FROM camt54 GROUP BY camt54_invo ) AS cf ON cf.camt54_invo = part_finv
LEFT JOIN invo AS iv ON iv.invo_id = part_invo
LEFT JOIN invo AS if ON if.invo_id = part_finv
JOIN evnt ON part_evnt = evnt_id
WHERE
    part_evnt = ?
ORDER BY $order
SQL_END
    $c->stash(
        partview => $partview,
        now => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return  $c->render(
        status => 200,
        template => 'partView'
    );
}


sub partList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my $data = $db->query(<<"SQL_END",$ev);
SELECT part_id, part_given, part_family, part_snr,part_email, part_publish, strftime('%Y-%m-%d %H:%M:%S',part_create_ts,'unixepoch') AS part_create_ts, part_mailinglist, part_enroller, partview_distance_km, partview_spon_chf, transport_name from partview where part_evnt = ? order by part_id;
SQL_END
    csv(in => $data->arrays->to_array,
        headers => $data->columns,
        out => \my $all);
    $c->res->headers->header('Content-Type','text/csv; charset=utf-8');
    $c->res->headers->header('Content-Disposition','attachment; filename=part-list.csv');
    $c->render(text => $all);
}

sub sponList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my $data = $db->query(<<"SQL_END",$ev);
SELECT distinct spon_invo, spon_name, spon_postaladdress, spon_email, spon_mailinglist,
strftime('%Y-%m-%d %H:%M:%S',invo_create_ts,'unixepoch') AS invo_create_ts,
invo_amount,
camt54_amount,
strftime('%Y-%m-%d %H:%M:%S',camt54_booking_ts,'unixepoch') AS camt54_booking_ts
   from spon
   join part on spon_part = part_id
   left join invo on invo_id = spon_invo
   left join camt54 on camt54_invo = spon_invo
   where part_evnt = ? AND part_cancellation_ts is NULL order by spon_invo;
SQL_END
    csv(in => $data->arrays->to_array,
        headers => $data->columns,
        out => \my $all);
    $c->res->headers->header('Content-Type','text/csv; charset=utf-8');
    $c->res->headers->header('Content-Disposition','attachment; filename=spon-list.csv');
    $c->render(text => $all);
}

sub snrPdf ($c) {
    my $pdf = O2hSrv::Model::Scard->new(
        app => $c->app,
        template => 'snr',
        log => $c->log,
        db => $c->db,
    );
    $c->res->headers->content_type('application/pdf');
    my $asset = Mojo::Asset::Memory->new;
    $asset->add_chunk($pdf->getPdf);
    $c->reply->asset($asset); 
}
sub scardPdf ($c) {
    $c->openapi->valid_input or return;
    my $pdf = O2hSrv::Model::Scard->new(
        app => $c->app,
        template => 'scard',
        log => $c->log,
        db => $c->db,
        lapkm => $c->param('lapkm')        
    );
    $c->res->headers->content_type('application/pdf');
    my $asset = Mojo::Asset::Memory->new;
    $asset->add_chunk($pdf->getPdf);
    $c->reply->asset($asset); 
}

sub shirtLabelPdf ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    my $note = $c->param('note');
    $note = $O2hSrv::Model::ShirtLabel::DEFAULT_NOTE
        unless defined $note and length $note;

    # this endpoint is opened by humans, so without the 'go' marker we
    # hand out a form instead of a PDF
    if (not $c->param('go')) {
        my $labels = $c->db->query(<<"SQL_END",$ev)->hash->{labels};
SELECT COUNT(*) AS labels
FROM part
JOIN shirt ON part_shirt = shirt_id
WHERE part_evnt = ?
AND part_cancellation_ts IS NULL
SQL_END
        my $perSheet = $O2hSrv::Model::ShirtLabel::PER_SHEET;
        $c->stash(
            labels   => $labels,
            perSheet => $perSheet,
            sheets   => int(($labels + $perSheet - 1) / $perSheet),
            note     => $note,
            now      => localtime->strftime("%d.%m.%Y %H:%M"),
        );
        return $c->render(
            status   => 200,
            template => 'shirtLabelForm',
        );
    }

    my $pdf = O2hSrv::Model::ShirtLabel->new(
        app    => $c->app,
        log    => $c->log,
        db     => $c->db,
        cutoff => scalar $c->param('cutoff'),
        note   => $note,
        skip   => $c->param('skip') // 0,
        xoff   => $c->param('xoff') // 0,
        yoff   => $c->param('yoff') // 0,
        grid   => $c->param('grid') ? 1 : 0,
    );
    $c->res->headers->content_type('application/pdf');
    $c->res->headers->content_disposition(
        'inline; filename=shirt-etiketten.pdf');
    my $asset = Mojo::Asset::Memory->new;
    $asset->add_chunk($pdf->getPdf);
    $c->reply->asset($asset);
}

sub gropList ($c) {
    $c->openapi->valid_input or return;
    my $ev = $c->app->evntId;
    return $c->render(text => "iiks") unless $c->param("pass") eq 'asdfh';
    my $db = $c->db;
    my @cols = qw(name contact iban address expected received);
    my $cols = join(",",@cols);
    my $data = $db->query(<<"SQL_END",$ev);
SELECT distinct
    grop_name AS name,
    gb.part_given || ' ' || gb.part_family || ' <' || gb.part_email || '>' AS contact,
    grop_act_iban AS iban,
    grop_act_address AS address,
    CASE WHEN grop_money THEN printf('%.0f',expected_chf) ELSE NULL END AS expected,
    CASE WHEN grop_money THEN printf('%.0f',received_chf) ELSE NULL END AS received
FROM
    grop
JOIN part AS gb ON grop_boss = gb.part_id
JOIN (SELECT
      count(*) as parts,
      part_grop,
        SUM(partview_spon_chf) * ( evnt.evnt_grop_percentage / 100.0) AS  expected_chf,
        SUM(sponview_received_chf) * ( evnt.evnt_grop_percentage / 100.0) AS received_chf
    FROM partview JOIN evnt ON part_evnt = evnt_id
    WHERE part_evnt = ?
    GROUP BY part_grop
) AS x ON x.part_grop = grop_id
WHERE parts > 1
ORDER BY grop_name
SQL_END
    csv(in => $data->arrays->to_array,
        headers => $data->columns,
        out => \my $all);
    $c->res->headers->header('Content-Type','text/csv; charset=utf-8');
    $c->res->headers->header('Content-Disposition','attachment; filename=grop-list.csv');
    $c->render(text => $all);
}

my %webResultsCache = ( ts => 0);
sub webResults ($c) {
    my $now = time;
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webResultsCache{ts} + 300 > $now) {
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
LEFT JOIN trackview ON part_tracktok = track_tracktok AND part_evnt = track_evnt
WHERE part_evnt = CAST(? AS INTEGER)
AND part_publish
AND CAST(dist AS REAL) > 0.1
ORDER BY CAST(chf AS REAL) DESC
SQL_END
    })
}

my %webDataCache = ( ts => 0);
sub webData ($c) {
    my $now = time;
    $c->stash(openapi_cors_allowed_origins => [qr{^https://.+}]);
    $c->openapi->cors_exchange->openapi->valid_input or return;
    if ($webDataCache{ts} + 300 > $now) {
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
FROM partview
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
    printf('%.0f',total_chf) AS total_chf,
    CASE WHEN grop_money THEN printf('%.0f',expected_chf) ELSE NULL END AS expected_chf,
    CASE WHEN grop_money THEN printf('%.0f',received_chf) ELSE NULL END AS received_chf,
    printf('%.0f',distance_km) AS distance_km,
    parts,
    pub_part
FROM
    grop
JOIN (SELECT
        part_grop,
        SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) || '/' || COUNT(*) AS parts,
        CASE WHEN SUM(CASE WHEN part_publish THEN 1 ELSE 0 END) > 0 THEN 'yes' ELSE NULL END AS pub_part,
        SUM(spon_fix) AS spon_fix,
        SUM(spon_pkm) AS spon_pkm,
        SUM(partview_spon_chf) AS total_chf,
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
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*sponview_received_chf ELSE sponview_received_chf END * evnt_localproject_percentage/100.0)) AS rctotallocalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*sponview_received_chf ELSE sponview_received_chf END * (1.0-evnt_localproject_percentage/100.0))) AS rctotalintlchf
FROM partview
JOIN evnt ON part_evnt = evnt_id
WHERE part_evnt = ?
SQL_END
    });
}

sub resultSummary ($c) {
    my $ev = $c->app->evntId;
    my $db = $c->db;
    my $distance_kid = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    part_yearofbirth,
    partview_distance_km,
    transport_name,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        PARTITION BY 
            transport_name
        ORDER BY partview_distance_km DESC
    ) as RANK
  FROM partview 
  WHERE
    part_evnt = ?
    AND partview_isakid = 1
    AND transport_order < 99
    AND partview_distance_km > 0
) 
WHERE
  rank <= 3 
ORDER BY transport_name
SQL_END
    my $distance_adult = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    partview_isakid,
    sex_name,
    part_sex,
    part_yearofbirth,
    partview_distance_km,
    transport_name,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        PARTITION BY 
            transport_name,
            part_sex
        ORDER BY partview_distance_km DESC
    ) as RANK
  FROM partview 
  WHERE
    part_evnt = ? 
    AND transport_order < 99
    AND partview_isakid = 0
    AND partview_distance_km > 0
) 
WHERE
  rank <= 3 
ORDER BY transport_name, part_sex DESC
SQL_END

    my $money = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    sex_name,
    partview_isakid,
    part_yearofbirth,
    partview_distance_km,
    partview_isakid,
    transport_name,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        PARTITION BY 
            partview_isakid
        ORDER BY sponview_expected_chf DESC
    ) as RANK
  FROM partview 
  WHERE
    part_evnt = ? 
    AND transport_order < 99
    AND partview_distance_km > 0
) 
WHERE
  rank <=  12
ORDER BY partview_isakid DESC
SQL_END
    my $oldest = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    sex_name,
    partview_isakid,
    part_yearofbirth,
    partview_distance_km,
    transport_name,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        PARTITION BY
            part_sex
        ORDER BY part_yearofbirth ASC
    ) as RANK
  FROM partview 
  WHERE
    part_evnt = ? 
    AND transport_order < 99
    AND partview_distance_km  > 0
) 
WHERE
  rank = 1
SQL_END
    my $youngest = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    sex_name,
    partview_isakid,
    part_yearofbirth,
    partview_distance_km,
    transport_name,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        ORDER BY part_yearofbirth DESC
    ) as RANK
  FROM partview 
  WHERE
    part_evnt = ? 
    AND transport_order < 99
    AND partview_distance_km > 0
) 
WHERE
  rank = 1
SQL_END
        my $summary = $db->query(<<"SQL_END",$ev)->hash;
SELECT
    COUNT(*) AS parts,
    SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN partview_distance_km > 0 AND transport_scard THEN 1 ELSE 0 END) AS central_completed,
    SUM(CASE WHEN transport_scard THEN 1 ELSE 0 END) AS central_registered,    
    printf('%.0f',SUM(partview_distance_km)) AS totalkm,
    printf('%.0f',SUM(partview_spon_chf)) AS totalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN evnt_grop_percentage/100.0*partview_spon_chf ELSE 0 END)) AS totalgropchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*partview_spon_chf ELSE partview_spon_chf END * evnt_localproject_percentage/100.0)) AS totallocalchf,
    printf('%.0f',SUM(CASE WHEN grop_money THEN (1.0-evnt_grop_percentage/100.0)*partview_spon_chf ELSE partview_spon_chf END * (1.0-evnt_localproject_percentage/100.0))) AS totalintlchf
FROM partview
JOIN evnt ON part_evnt = evnt_id
WHERE part_evnt = ?
SQL_END
    $c->stash(
        distance_kid => $distance_kid,
        distance_adult => $distance_adult,
        money => $money,
        oldest => $oldest,
        youngest => $youngest,
        summary => $summary,
        now => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return  $c->render(
        status => 200,
        template => 'resultSummary'
    );
}


sub stadtResult ($c) {
    my $ev = $c->app->evntId;
    my $db = $c->db;

    # Top 3 by distance, per class. Herren and Damen are the adults split by
    # sex, Kinder are all children together. rank() keeps ties, so a class may
    # show more than three rows.
    my $distance = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    part_yearofbirth,
    partview_distance_km,
    grop_name,
    sponview_expected_chf,
    CASE
        WHEN partview_isakid THEN 'Kinder'
        WHEN sex_name = 'male' THEN 'Herren'
        WHEN sex_name = 'female' THEN 'Damen'
        ELSE 'Weitere'
    END AS class,
    CASE
        WHEN partview_isakid THEN 3
        WHEN sex_name = 'male' THEN 1
        WHEN sex_name = 'female' THEN 2
        ELSE 4
    END AS class_order,
    rank() OVER (
        PARTITION BY
            CASE
                WHEN partview_isakid THEN 'Kinder'
                WHEN sex_name = 'male' THEN 'Herren'
                WHEN sex_name = 'female' THEN 'Damen'
                ELSE 'Weitere'
            END
        ORDER BY partview_distance_km DESC
    ) AS rank
  FROM partview
  WHERE
    part_evnt = ?
    AND transport_scard = 1
    AND partview_distance_km > 0
)
WHERE rank <= 3
ORDER BY class_order, rank, part_family
SQL_END

    # Top 6 by sponsor money, children and adults in one list.
    my $money = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_snr,
    part_given,
    part_family,
    part_yearofbirth,
    partview_isakid,
    partview_distance_km,
    grop_name,
    sponview_expected_chf,
    rank() OVER (
        ORDER BY sponview_expected_chf DESC
    ) AS rank
  FROM partview
  WHERE
    part_evnt = ?
    AND transport_scard = 1
    AND partview_distance_km > 0
    AND sponview_expected_chf > 0
)
WHERE rank <= 6
ORDER BY rank, part_family
SQL_END

    # Biggest group by registered city runners, whether or not they finished.
    my $grop = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    grop_name,
    COUNT(*) AS members,
    SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) AS finishers,
    SUM(partview_distance_km) AS totalkm,
    SUM(COALESCE(sponview_expected_chf,0)) AS totalchf,
    rank() OVER (
        ORDER BY COUNT(*) DESC
    ) AS rank
  FROM partview
  WHERE
    part_evnt = ?
    AND transport_scard = 1
    AND grop_id IS NOT NULL
  GROUP BY grop_id
)
WHERE rank <= 3
ORDER BY rank, grop_name
SQL_END

    # Oldest and youngest of the city runners who finished. rank() keeps ties,
    # so a shared birth year shows every person who has it.
    my $age = $db->query(<<"SQL_END",$ev,$ev)->hashes->to_array;
SELECT * FROM (
  SELECT
    part_given,
    part_family,
    part_yearofbirth,
    partview_distance_km,
    grop_name,
    'Älteste' AS label,
    1 AS label_order,
    rank() OVER (ORDER BY part_yearofbirth ASC) AS rank
  FROM partview
  WHERE part_evnt = ? AND transport_scard = 1 AND partview_distance_km > 0
)
WHERE rank = 1
UNION ALL
SELECT * FROM (
  SELECT
    part_given,
    part_family,
    part_yearofbirth,
    partview_distance_km,
    grop_name,
    'Jüngste' AS label,
    2 AS label_order,
    rank() OVER (ORDER BY part_yearofbirth DESC) AS rank
  FROM partview
  WHERE part_evnt = ? AND transport_scard = 1 AND partview_distance_km > 0
)
WHERE rank = 1
ORDER BY label_order, part_family
SQL_END

    # City-run figures for the footer line.
    my $summary = $db->query(<<"SQL_END",$ev)->hash;
SELECT
    COUNT(*) AS registered,
    SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) AS completed,
    SUM(partview_distance_km) AS totalkm,
    SUM(COALESCE(partview_spon_chf,0)) AS totalchf
FROM partview
WHERE part_evnt = ? AND transport_scard = 1
SQL_END

    # Event-wide money and kilometres, split into the city run and everything
    # else. "Dezentral" also covers people who registered but did not take part,
    # since their sponsor money still counts. Groups that take a cut keep
    # evnt_grop_percentage of what their members raise; whatever is left is
    # split between the local and the international project.
    my $total = $db->query(<<"SQL_END",$ev)->hashes->to_array;
SELECT
    CASE
        WHEN transport_scard = 1 THEN 'Laufen in der Stadt'
        ELSE 'Dezentral'
    END AS category,
    CASE WHEN transport_scard = 1 THEN 1 ELSE 2 END AS category_order,
    COUNT(*) AS parts,
    SUM(CASE WHEN partview_distance_km > 0 THEN 1 ELSE 0 END) AS completed,
    SUM(partview_distance_km) AS totalkm,
    SUM(COALESCE(partview_spon_chf,0)) AS totalchf,
    SUM(CASE WHEN grop_money
             THEN evnt_grop_percentage/100.0*COALESCE(partview_spon_chf,0)
             ELSE 0 END) AS gropchf,
    SUM(CASE WHEN grop_money
             THEN (1.0-evnt_grop_percentage/100.0)*COALESCE(partview_spon_chf,0)
             ELSE COALESCE(partview_spon_chf,0) END
        * evnt_localproject_percentage/100.0) AS localchf,
    SUM(CASE WHEN grop_money
             THEN (1.0-evnt_grop_percentage/100.0)*COALESCE(partview_spon_chf,0)
             ELSE COALESCE(partview_spon_chf,0) END
        * (1.0-evnt_localproject_percentage/100.0)) AS intlchf
FROM partview
JOIN evnt ON part_evnt = evnt_id
WHERE part_evnt = ?
GROUP BY category
ORDER BY category_order
SQL_END

    # Drop a category that raised nothing and covered no distance, then round.
    # Rounding each figure on its own leaves the printed rows off by a franc, so
    # the international share is derived from the rest instead: that keeps the
    # total exact and makes every row add up. Summing the already rounded
    # categories then makes every column add up too.
    $total = [grep { $_->{totalchf} > 0 or $_->{totalkm} > 0 } @$total];
    my @sums = qw(parts completed totalkm totalchf gropchf localchf intlchf);
    my %grand = (category => 'Total', is_total => 1, map { $_ => 0 } @sums);
    for my $row (@$total) {
        $row->{$_} = sprintf('%.0f',$row->{$_} // 0)
            for qw(parts completed totalkm totalchf gropchf localchf);
        $row->{intlchf} = $row->{totalchf} - $row->{gropchf} - $row->{localchf};
        $grand{$_} += $row->{$_} for @sums;
    }
    push @$total, \%grand if @$total;

    $c->stash(
        distance => $distance,
        money    => $money,
        grop     => $grop,
        total    => $total,
        age      => $age,
        summary  => $summary,
        evntName => $db->select('evnt','evnt_name',{evnt_id => $ev})->hash->{evnt_name},
        now      => localtime->strftime("%d.%m.%Y %H:%M")
    );
    return $c->render(
        status   => 200,
        template => 'stadtResult'
    );
}

1;
