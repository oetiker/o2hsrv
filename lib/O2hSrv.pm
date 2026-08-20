package O2hSrv;
use CallBackery::Translate qw(trm);

use Mojo::Base 'CallBackery', -signatures;
use CallBackery::Model::ConfigJsonSchema;
use Mojo::Util qw(dumper);
use Mojo::SQLite;
use SQL::Abstract::Pg;
use Digest::SHA;
use O2hSrv::Model::User;
use I18N::AcceptLanguage;

trm('User');
trm('Reset Password');
trm('Register New Account');
trm('Anmeldung');
trm('Meine Gruppe');
trm('Meine Teilnehmenden');
trm("Running");
trm("Bike");
trm("Inline-Skates");
trm("Trottinette");
trm("Adult L 56W76L");
trm("Adult M 51W73L");
trm("Adult S 45W71L");
trm("Adult XL 61W78L");
trm("Adult XXL 66W81L");
trm("Kid 110/116 W3144L");
trm("Kid 122/128 34W49L");
trm("Kid 134/140 38W56L");
trm("Kid 98/104 29W40L");
trm("Teen 146/152 42W62L");
trm("Teen 158/164 46W67L");

=head1 NAME

O2hSrv - the application class

=head1 SYNOPSIS

 use Mojolicious::Commands;
 Mojolicious::Commands->start_app('O2hSrv');

=head1 DESCRIPTION

Configure the mojolicious engine to run our application logic

=cut

=head1 ATTRIBUTES

O2hSrv has all the attributes of L<CallBackery> plus:

=cut

=head2 config

use our own plugin directory and our own configuration file:

=cut

has config => sub ($self) {
    my $config = CallBackery::Model::ConfigJsonSchema->new(
        app => $self,
        file => $ENV{O2hSrv_CONFIG} || $self->home->rel_file('etc/o2hsrv.yaml')
    );
    my $s = $config->schema->{properties}{BACKEND};
    $s->{properties}{evnt_id} = {
        type => 'number'
    };
    $s->{properties}{sender_address} = {
        type => 'string'
    };
    $s->{properties}{base_url} = {
        type => 'string'
    };
    $s->{properties}{bcc} = {
        type => 'string'
    };
    $s->{properties}{envelope_from} = {
        type => 'string'
    };
    $s->{properties}{latex} = {
        type => 'string'
    };
    $s->{properties}{camthost} = {
        type => 'string'
    };
    $s->{properties}{camtroot} = {
        type => 'string'
    };
    $s->{properties}{camtskiprx} = {
        type => 'string'
    };
    # merge event specific translations
    
    unshift @{$config->pluginPath}, __PACKAGE__.'::GuiPlugin';
    return $config;
};

has evntId => sub ($self) {
    $self->config->cfgHash->{BACKEND}{evnt_id};
};

has evntTag => sub ($self) {
    $self->log->debug($self->evntId);
    eval {
        $self->database->sql->db->select('evnt','evnt_tag',{
            evnt_id => int($self->evntId)})->hash->{evnt_tag}
    } or "non-existatant-event-".$self->evntId;
};

has evntLangs => sub ($self) {
    my @lngs = split(/\s*,\s*/,$self->database->sql->db->select('evnt',undef,{
        evnt_id => $self->evntId
    })->hash->{evnt_langs});
    return \@lngs;
};

has database => sub ($self) {
    my $database = $self->SUPER::database();
    $database->sql->migrations
        ->name('O2hSrvBaseDB')
        ->from_data(__PACKAGE__,'appdb.sql')
        ->migrate;
    return $database;
};

has mailTransport => sub ($self) {
    if ($ENV{HARNESS_ACTIVE}) {
        require Email::Sender::Transport::Test;
        return Email::Sender::Transport::Test->new
    }
    return;
};

has userObject => sub ($self) {
    O2hSrv::Model::User->new();
};

sub startup ($self) {
    unshift @{$self->commands->namespaces},  __PACKAGE__.'::Command';
    $self->database; # make sure database migration is done


    # GET renders the public sponsoring form, OPTIONS answers the CORS
    # preflight so the form can be fetched/embedded from another origin.
    $self->routes->any([qw(GET OPTIONS)] => '/:partId' => [ partId => qr/\d+/ ])->to(
        controller => 'Sponsor',
        action => 'goForm'
    );

    $self->helper(
        userLang => sub ($c) {
            my $lang;
            if ($c->can('req')) {
                return ( $c->req->json('/params/2/qxLocale')
                || I18N::AcceptLanguage
                    ->new(defaultLanguage=>'de',strict=>0)
                    ->accepts($c->req->headers->accept_language,$self->evntLangs));
            }
            return 'de';
        }
    );
    $self->helper(
        lngTmpl => sub ($c,$tmpl,%args){
            $args{ext} //='html';
            $args{lng} //= ( $c->userLang // 'de');
            $args{tag} //= $self->evntTag;
            for my $lng ($args{lng},'de'){
                my $base_tag = $args{tag}.'/'.$tmpl.'.'.$lng;
                my $base = $tmpl.'.'.$lng;
                if (-r $self->home->child('templates',$base_tag.'.'.$args{ext}.'.ep')) {
                    return $base_tag;
                }
                if (-r $self->home->child('templates',$base.'.'.$args{ext}.'.ep')) {
                    return $base;
                }
            }
            $self->log->error("Falling back to $tmpl.de");
            return $tmpl.'.de';
        }
    );
    $self->plugin("OpenAPI" => {
        spec => $self->home->child('share', 'openapi.yaml'),
        schema => 'v3',
        render_specification => 1,
        render_specification_for_paths => 1,
    });
    $self->SUPER::startup();
    # only at this point the translations have been read
    my $tr = $self->config->cfgHash->{FRONTEND}{TRANSLATIONS} ;
    my $trx = $self->config->getTranslations({
        path=>$self->home->rel_file('share/'.$self->evntTag)
    });
    for my $l (keys %$trx) {
        for my $k (keys %{$trx->{$l}}) {
            $tr->{$l}{$k} = $trx->{$l}{$k};
        }
    }

}



1;

=head1 COPYRIGHT

Copyright (c) 2020 by Tobias Oetiker. All rights reserved.

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=cut

__DATA__

@@ appdb.sql

-- 1 up

CREATE TABLE evnt (
    evnt_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    evnt_name TEXT NOT NULL,
    evnt_url TEXT NOT NULL,
    evnt_duration_s INTEGER NOT NULL,
    evnt_start_official_ts INTEGER NOT NULL,
    evnt_start_first_ts INTEGER INTEGER NOT NULL,
    evnt_start_last_ts INTEGER INTEGER NOT NULL,
    evnt_kid_year INTEGER NOT NULL,
    evnt_localproject_percentage DOUBLE NOT NULL,
    evnt_grop_percentage DOUBLE NOT NULL,
    evnt_lap_km DOUBLE
);

CREATE TABLE sex (
    sex_id INTEGER NOT NULL PRIMARY KEY,
    sex_name TEXT
);

INSERT INTO sex (sex_name) VALUES ('female'),('male');



CREATE TABLE tracktok (
    tracktok_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    tracktok_tag TEXT UNIQUE,
    tracktok_pubkey BLOB UNIQUE,
    tracktok_create_ts INTEGER
);

CREATE TABLE track (
    track_id  INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    track_evnt INTEGER NOT NULL REFERENCES evnt(evnt_id),
    track_tracktok INTEGER NOT NULL REFERENCES tracktok(tracktok_id),
    track_start_ts INTEGER NOT NULL,
    track_duration_s INTEGER NOT NULL,
    track_distance_m INTEGER NOT NULL,
    track_up_m INTEGER,
    track_down_m INTEGER,
    track_steps INTEGER
);

CREATE TABLE daso (
    daso_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    daso_key TEXT UNIQUE,
    daso_desc TEXT
);

INSERT INTO daso ('daso_key','daso_desc')
    VALUES ('tracktok','TrackTok Measurement'),('self','Self Reported'),('official', 'Official Count');

CREATE TABLE shirt (
    shirt_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    shirt_evnt INTEGER NOT NULL REFERENCES evnt(evnt_id),
    shirt_name TEXT NOT NULL,
    shirt_price DOUBLE NOT NULL
);
CREATE UNIQUE INDEX shirtev ON shirt(shirt_evnt,shirt_name);

CREATE TABLE part (
    part_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    part_evnt INTEGER NOT NULL REFERENCES evnt(evnt_id),
    part_given TEXT NOT NULL,
    part_family TEXT NOT NULL,
    part_sex INTEGER NOT NULL REFERENCES sex(sex_id),
    part_yearofbirth INTEGER NOT NULL,
    part_email TEXT,
    part_email_validated_ts INTEGER,
    part_relay BOOLEAN NOT NULL DEFAULT false,
    part_publish BOOLEAN NOT NULL DEFAULT false,
    part_mailinglist BOOLEAN NOT NULL DEFAULT false,
    part_tracktok INTEGER REFERENCES tracktok(tracktok_id),
    part_grop INTEGER REFERENCES grop(grop_id),
    part_shirt INTEGER REFERENCES shirt(shirt_id),
    part_shirt_address TEXT,
    part_hash TEXT,
    part_enroller INTEGER REFERENCES part(part_id),
    part_distance_km DOUBLE,
    part_distance_daso REFERENCES daso(daso_id),
    part_create_ts INTEGER NOT NULL,
    part_cancellation_ts INTEGER
);

CREATE UNIQUE INDEX partev ON part(part_evnt,part_email);


CREATE TABLE spon (
    spon_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    spon_part INTEGER NOT NULL REFERENCES part(part_id),
    spon_email TEXT NOT NULL,
    spon_name TEXT NOT NULL,
    spon_postaladdress TEXT,
    spon_fix DOUBLE,
    spon_pkm DOUBLE,
    spon_created_ts INTEGER NOT NULL,
    spon_emailed_ts INTEGER,
    spon_refused_ts INTEGER,
    spon_confirmed_ts INTEGER
);

CREATE TABLE grop (
    grop_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    grop_evnt INTEGER NOT NULL REFERENCES evnt(evnt_id),
    grop_boss INTEGER NOT NULL REFERENCES part(part_id),
    grop_name TEXT NOT NULL,
    grop_private BOOL NOT NULL default FALSE,
    grop_money BOOL NOT NULL default FALSE,
    grop_act_iban TEXT,
    grop_act_address TEXT,
    grop_project TEXT
);

CREATE UNIQUE INDEX gropev ON grop(grop_evnt,grop_name);
CREATE UNIQUE INDEX gropevb ON grop(grop_evnt,grop_boss);

-- 2 up

CREATE TABLE invo (
    invo_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    invo_type TEXT NOT NULL,
    invo_create_ts INTEGER NOT NULL,
    invo_storno_ts INTEGER,
    invo_replaced_by_invo INTEGER REFERENCES invo(invo_id)
);

ALTER TABLE part ADD part_invo INTEGER REFERENCES invo(invo_id);
ALTER TABLE spon ADD spon_invo INTEGER REFERENCES invo(invo_id);

-- 3 up

CREATE TABLE camt54 (
    camt54_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    camt54_ref TEXT NOT NULL UNIQUE,
    camt54_invo INTEGER NOT NULL REFERENCES invo(invo_id),
    camt54_amount DOUBLE NOT NULL,
    camt54_xml TEXT NOT NULL,
    camt54_currency TEXT NOT NULL,
    camt54_dbtr TEXT,
    camt54_create_ts INTEGER NOT NULL,
    camt54_booking_ts INTEGER NOT NULL
);

-- 4 up

ALTER TABLE invo ADD invo_amount DOUBLE;

-- 5 up

CREATE VIEW trackview AS SELECT DISTINCT
        a.track_tracktok,
        a.track_duration_s,
        a.track_distance_m,
        a.track_distance_m / 1000.0 AS trackview_distance_km,
        CASE
            WHEN 1000 * a.track_duration_s / a.track_distance_m  < 3600
            THEN 1000 * a.track_duration_s / a.track_distance_m
            ELSE NULL
        END AS trackview_speed,
        a.track_start_ts,
        a.track_evnt
    FROM track AS a
    JOIN (SELECT
            track_tracktok,
            track_evnt,
            MAX(track_distance_m+track_duration_s/100000.0) AS distdur
        FROM track
        WHERE track_distance_m > 0
        GROUP by track_evnt,track_tracktok) AS b
    ON a.track_tracktok = b.track_tracktok
        AND a.track_evnt = b.track_evnt
    AND a.track_distance_m + a.track_duration_s / 100000.0 = distdur;

CREATE VIEW sponview AS SELECT spon_part,
        COALESCE(SUM(spon_fix),0.0) AS spon_fix,
        COALESCE(SUM(spon_pkm),0.0) AS spon_pkm
    FROM spon
    WHERE spon_confirmed_ts > 0
    GROUP by spon_part;

CREATE VIEW partview AS
    SELECT *,
    partview_distance_km * spon_pkm + spon_fix AS partview_spon_chf
    FROM ( SELECT *,
        CASE
            WHEN part_distance_km > 0.0
            THEN part_distance_km
            WHEN trackview_distance_km > 0.0
            THEN trackview_distance_km
            ELSE 0.0
        END AS partview_distance_km
        FROM part
        LEFT JOIN grop ON part_grop = grop_id
        LEFT JOIN trackview
            ON track_tracktok = part_tracktok AND track_evnt = part_evnt
        LEFT JOIN sponview ON spon_part = part_id
    );

UPDATE spon
SET spon_name = TRIM(spon_name),
    spon_email = TRIM(spon_email),
    spon_postaladdress = TRIM(spon_postaladdress);

-- 6 up

ALTER TABLE evnt ADD evnt_tag TEXT NOT NULL DEFAULT '-';
ALTER TABLE evnt ADD evnt_langs TEXT NOT NULL DEFAULT 'de';
ALTER TABLE spon ADD spon_lang TEXT NOT NULL DEFAULT 'de';

-- 7 up

CREATE VIEW invoview AS SELECT
    invo_id,
    SUM(camt54_amount) / MAX(invo_amount) AS invoview_ratio
    FROM invo JOIN camt54 ON invo_id = camt54_invo
    WHERE invo_amount > 0
    GROUP BY invo_id;

CREATE VIEW partdistview AS
    SELECT part_id,
        CASE
            WHEN part_distance_km > 0.0
            THEN part_distance_km
            WHEN trackview_distance_km > 0.0
            THEN trackview_distance_km
            ELSE 0.0
        END AS partdistview_distance_km,
        trackview.*
    FROM part
    LEFT JOIN trackview
        ON track_tracktok = part_tracktok AND track_evnt = part_evnt;

DROP VIEW sponview;
CREATE VIEW sponview AS
    SELECT
        spon_part,
        COALESCE(SUM(spon_fix),0.0) AS spon_fix,
        COALESCE(SUM(spon_pkm),0.0) AS spon_pkm,
        SUM(COALESCE(spon_fix,0.0)+COALESCE(spon_pkm,0.0)*partdistview_distance_km) AS sponview_expected_chf,
        SUM((COALESCE(spon_fix,0.0)+COALESCE(spon_pkm,0.0)*partdistview_distance_km)*invoview_ratio) AS sponview_received_chf
    FROM spon
    JOIN partdistview ON spon_part = part_id
    LEFT JOIN invoview ON spon_invo = invo_id
    WHERE spon_confirmed_ts > 0
    GROUP by spon_part;

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id;

-- 8 up

ALTER TABLE spon ADD spon_mailinglist BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE part ADD part_transport INTEGER REFERENCES transport(transport_id);

CREATE TABLE transport (
    transport_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    transport_evnt INTEGER NOT NULL REFERENCES evnt(event_id),
    transport_name TEXT NOT NULL
);

-- 9 up

ALTER TABLE evnt ADD evnt_shirtaddr BOOLEAN NOT NULL DEFAULT true;

-- 10 up

INSERT INTO sex (sex_name) VALUES ('other');

-- 11 up

ALTER TABLE evnt ADD evnt_smtp TEXT;
ALTER TABLE evnt ADD evnt_bcc TEXT;
ALTER TABLE evnt ADD evnt_from TEXT;

-- 12 up

ALTER TABLE evnt ADD evnt_hide_token BOOLEAN NOT NULL DEFAULT false;

-- 13 up

ALTER TABLE evnt ADD evnt_fee DOUBLE;
ALTER TABLE evnt ADD evnt_fee_age INTEGER;
ALTER TABLE evnt ADD evnt_shirt_postage DOUBLE;
ALTER TABLE part ADD part_snr INTEGER;
ALTER TABLE part ADD part_finv INTEGER REFERENCES invo(invo_id);
ALTER TABLE transport ADD transport_scard BOOLEAN NOT NULL DEFAULT false;


COMMIT;
PRAGMA foreign_keys=off;
BEGIN;

CREATE TABLE transport_new (
    transport_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    transport_evnt INTEGER NOT NULL REFERENCES evnt(evnt_id),
    transport_name TEXT NOT NULL,
    transport_scard BOOLEAN NOT NULL DEFAULT false
);

INSERT INTO transport_new SELECT * from transport;
DROP TABLE transport;
ALTER TABLE transport_new RENAME to transport;
COMMIT;
PRAGMA foreign_keys=on;
BEGIN;

-- 14 up

ALTER TABLE transport ADD transport_desc TEXT NOT NULL DEFAULT '-';
ALTER TABLE transport ADD transport_order INTEGER;

-- 15 up

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id
    WHERE part_cancellation_ts IS NULL;

-- 16 up

ALTER TABLE part ADD part_lapcount DOUBLE;

DROP VIEW partdistview;
CREATE VIEW partdistview AS
    SELECT part_id,
        CASE
            WHEN part_distance_km > 0.0
            THEN part_distance_km
            WHEN part_lapcount > 0
            THEN evnt_lap_km * part_lapcount
            WHEN trackview_distance_km > 0.0
            THEN trackview_distance_km
            ELSE 0.0
        END AS partdistview_distance_km,
        trackview.*
    FROM part
    JOIN evnt ON part_evnt = evnt_id
    LEFT JOIN trackview
        ON track_tracktok = part_tracktok AND track_evnt = part_evnt;

-- 20 up

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,transport.*,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id
    LEFT JOIN transport ON part_transport = transport_id
    WHERE part_cancellation_ts IS NULL;

-- 23 up

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,transport.*,sex_name,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf,
      CAST(part_yearofbirth AS REAL) >= CAST(evnt_kid_year AS REAL) AS partview_isakid
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    JOIN sex ON part_sex = sex_id
    JOIN evnt ON part_evnt = evnt_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id
    LEFT JOIN transport ON part_transport = transport_id
    WHERE part_cancellation_ts IS NULL;

-- 32 up

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,transport.*,sex_name,shirt.*,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf,
      COALESCE(cv.camt54_amount,0.0) + COALESCE(cf.camt54_amount,0.0) AS fee_paid,
      COALESCE(iv.invo_amount,0.0) + COALESCE(if.invo_amount,0.0) AS fee_invo,
      CAST(part_yearofbirth AS REAL) >= CAST(evnt_kid_year AS REAL) AS partview_isakid
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    JOIN sex ON part_sex = sex_id
    JOIN evnt ON part_evnt = evnt_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id
    LEFT JOIN transport ON part_transport = transport_id
    LEFT JOIN (SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
        FROM camt54 GROUP BY camt54_invo) AS cv ON part_invo = cv.camt54_invo AND part_invo != part_finv
    LEFT JOIN (SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
        FROM camt54 GROUP BY camt54_invo) AS cf ON part_finv = cf.camt54_invo 
    LEFT JOIN invo AS iv ON iv.invo_id = part_invo AND part_invo != COALESCE(part_finv,0)
    LEFT JOIN invo AS if ON if.invo_id = part_finv 
    LEFT JOIN shirt ON part_shirt = shirt_id
    WHERE part_cancellation_ts IS NULL;

-- 33 up

DROP VIEW partview;
CREATE VIEW partview AS
    SELECT part.*,grop.*,sponview.*,transport.*,sex_name,shirt.*,
      partdistview_distance_km AS partview_distance_km,
      sponview_expected_chf AS partview_spon_chf,
      COALESCE(cv.camt54_amount,0.0) + COALESCE(cf.camt54_amount,0.0) AS fee_paid,
      COALESCE(iv.invo_amount,0.0) + COALESCE(if.invo_amount,0.0) AS fee_invo,
      CAST(part_yearofbirth AS REAL) >= CAST(evnt_kid_year AS REAL) AS partview_isakid
    FROM part
    JOIN partdistview ON partdistview.part_id = part.part_id
    JOIN sex ON part_sex = sex_id
    JOIN evnt ON part_evnt = evnt_id
    LEFT JOIN sponview ON spon_part = part.part_id
    LEFT JOIN grop ON part_grop = grop_id
    LEFT JOIN transport ON part_transport = transport_id
    LEFT JOIN (SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
        FROM camt54 GROUP BY camt54_invo) AS cv ON part_invo = cv.camt54_invo AND part_invo != COALESCE(part_finv,0)
    LEFT JOIN (SELECT camt54_invo, SUM(camt54_amount) AS camt54_amount 
        FROM camt54 GROUP BY camt54_invo) AS cf ON part_finv = cf.camt54_invo 
    LEFT JOIN invo AS iv ON iv.invo_id = part_invo AND part_invo != COALESCE(part_finv,0)
    LEFT JOIN invo AS if ON if.invo_id = part_finv 
    LEFT JOIN shirt ON part_shirt = shirt_id
    WHERE part_cancellation_ts IS NULL;
