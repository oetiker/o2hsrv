package O2hSrv::Controller::TrackTokApi;

use Mojo::Base 'Mojolicious::Controller',-signatures;
use Mojo::Util qw(dumper b64_decode);
use Crypt::Ed25519;
use String::Random qw(random_regex);

sub db ($c) {
    $c->app->database->sql->db;
}

sub track ($self) {
    my $c = $self->openapi->valid_input or return;
    my $req = $c->req->json;
    $self->log->debug(dumper $req);
    my $pk = b64_decode($req->{pubKey});
    my $sign = b64_decode($req->{signature});
    my $nonce = b64_decode($req->{nonce});
    my $pl = join("",map { $req->{$_} } qw(event start_ts));
    my $trackCnt = 0;
    for my $track (@{$req->{tracks}}) {
        $pl .= join("",map { $track->{$_} } 
        qw(distance_m duration_s up_m down_m 
        steps) );
        $trackCnt++;
    }
    # $self->log->debug(join(", ",map { ord($_) } split //, $pk.$nonce.$pl));
    if (not Crypt::Ed25519::verify 
        $pk.$nonce.$pl, $pk, $sign){
        $self->log->error("invalid signature refused");
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'invalid signature'
            }]
        });
    }
    
    my $tok = $c->db->select('tracktok','*',{
        tracktok_pubkey => $pk
    })->hash;
    
    if (not $tok) {
        $self->log->error("track from unregisterd token refused");
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'tracktok not registerd'
            }]
        });
    }
    # return something fun in testmode
    return $c->render(openapi => [
        {
            distance_m => 123,
            name => 'The Rest'
        },
        {
            distance_m => $trackCnt  
                ? $req->{tracks}[-1]{distance_m} : 0,
            name => 'Your Name'
        }
    ]) if $req->{event} == 0;

    my $evnt = $c->db->select('evnt',undef,{
        evnt_id => $req->{event}
    })->hash or do {
        $self->log->error("event $req->{event} not found");
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'evnt not found'
            }]
        });
    };

    if ($req->{start_ts} < $evnt->{evnt_start_first_ts}) {
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'event has not yet started'
            }]
        });
    }
    if ($req->{start_ts} > $evnt->{evnt_start_last_ts}) {
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'event is over'
            }]
        });
    }
    
    my $db = $self->db;
    my $tx = $db->begin;
    for my $track (@{$req->{tracks}}) {
        if ($track->{duration_s} > $evnt->{evnt_duration_s}) {
            $self->log->error("ignoring overtime record: ".dumper($track));
            next;
        }
        $db->insert('track',{
            track_tracktok => $tok->{tracktok_id},
            track_evnt => $req->{event},
            track_start_ts => $req->{start_ts},
            (map {
                ("track_$_" => $track->{$_})
            } qw(distance_m duration_s up_m 
                down_m steps)),
        });
    }
    $tx->commit;

    my $dur = $trackCnt ? int($req->{tracks}[-1]{duration_s}) : $evnt->{evnt_duration_s};
    my $dur_start = $trackCnt ? $dur - 5*60 : 1;
    my $evnt_id = int($req->{event});
    my $snaps = $db->query(<<SQL_END)->hashes;
    SELECT 
        CAST(
            CAST(MAX(track_distance_m) AS FLOAT)
            / CAST(MAX(track_duration_s) AS FLOAT)
            * CAST($dur AS FLOAT)
        AS INTEGER) AS distance_m,
        part_given || ' ' || part_family || ' (' || part_id || ')' AS name
    FROM track
        JOIN part ON track_tracktok = part_tracktok and part_publish
    WHERE track_evnt = $evnt_id 
        AND track_duration_s <= $dur
        AND track_duration_s > $dur_start
    GROUP BY name
    ORDER BY distance_m DESC
SQL_END
    return $c->render(openapi => $snaps ? $snaps->to_array : []);
}


sub register ($self) {
    my $c = $self->openapi->valid_input or return;
    my $req = $c->req->json;
    my $pk = b64_decode($req->{pubKey});
    my $sign = b64_decode($req->{signature});
    my $nonce = b64_decode($req->{nonce});
    if (Crypt::Ed25519::verify $pk.$nonce, $pk, $sign){
        my $rec = $c->db->select('tracktok','*',{
            tracktok_pubkey => $pk
        })->hash;
        if (not $rec) {
            while (1) {
                $rec = {};
                my $tag = 
                    random_regex('[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}');
                my $id = eval {
                    $c->db->insert('tracktok',{
                        tracktok_tag => $tag,
                        tracktok_pubkey => $pk,
                        tracktok_create_ts => time,
                    })->last_insert_id;
                };                
                $rec = {
                    tracktok_tag => $tag,
                    tracktok_id => $id,
                };
                last if not $@;
                $self->log->error("oops duplicate token tag: $tag");
            }
        }        
        $self->log->debug("matching $req->{pubKey} to $rec->{tracktok_tag}");
        return $c->render(openapi => {
            tag => $rec->{tracktok_tag},
            events => $c->evnts($rec->{tracktok_id})
        });
    }
    else {
        return $c->render(status => 404, openapi => {
            status => 404,
            errors => [{
                message => 'invalid signature'
            }]
        });
    }
}

sub evnts ($c,$tracktok) {
    my $parts = $c->db->query(<<SQL_END,$tracktok,time)->hashes;
    SELECT part_evnt, part_given, part_family, evnt.*
    FROM part
    JOIN evnt ON evnt_id = part_evnt
    WHERE part_tracktok = CAST(? AS INTEGER)
        AND evnt_start_last_ts > CAST(? AS INTEGER);
SQL_END
    my %evnts;
    $parts->each(sub ($part,$idx) {
        my $evnt = $evnts{$part->{evnt_id}} //= {
            duration_s => $part->{evnt_duration_s},
            start_first_ts => $part->{evnt_start_first_ts},
            start_official_ts => $part->{evnt_start_official_ts},
            start_last_ts => $part->{evnt_start_last_ts},
            name => $part->{evnt_name},
            id => $part->{evnt_id}
        };
        push @{$evnt->{parts}}, $part->{part_given}.' '.$part->{part_family};
    });
    my @evnts;
    for my $id (sort { 
        $evnts{$b}{evnt_start_first_ts} 
        <=> $evnts{$a}{evnt_start_first_ts}
    } keys %evnts){
        push @evnts, $evnts{$id}
    }
    $c->log->debug(dumper \@evnts);
    return \@evnts;
}


1;