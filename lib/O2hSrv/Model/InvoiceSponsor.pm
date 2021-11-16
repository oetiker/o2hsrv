package O2hSrv::Model::InvoiceSponsor;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;

has 'template';

has sponId => sub ($self) {
    die "sponId must be configured";
};

has args => sub ($self) {
    my $now = time;
    my $ivdata = $self->db->query(<<'SQL_END',$self->sponId,$now)->hashes->to_array;
SELECT DISTINCT b.*,
    COALESCE(1.0*b.spon_pkm,0.0) AS pkm_chf,
    COALESCE(1.0*b.spon_fix,0.0) AS fix_chf,
    COALESCE(1.0*partview_distance_km,0.0) AS distance_km,
    partview.part_given || ' ' || partview.part_family AS part_name,
    partview.part_id,
    grop_name,
    grop_money,
    evnt_name,
    evnt_tag,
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
        AND a.spon_id = ?
    JOIN partview ON b.spon_part = partview.part_id
    JOIN part 
        ON a.spon_part = part.part_id
        AND part.part_evnt = partview.part_evnt
    JOIN evnt ON partview.part_evnt = evnt_id
        AND evnt_start_last_ts + evnt_duration_s < CAST(? AS INTEGER)
SQL_END
    return unless @$ivdata;
    my $sum = 0;
    #$self->log->debug("data:".dumper $ivdata);
    for my $rec (@$ivdata) {
        $sum += ($rec->{fix_chf}||0);
        $sum += ($rec->{distance_km}||0) * ($rec->{pkm_chf}||0);
    }
    return unless $sum > 0;
    $sum = int($sum*20+0.5)/20.0;
    my $invo_create_ts;
    my $invo_id = $ivdata->[0]->{spon_invo};
    if (not $invo_id) {
        $invo_create_ts = time;
        my $db = $self->db;
        my $tx;
        if ($db->dbh->sqlite_get_autocommit) {
            # unless we already in a transaction?
            $tx = $db->begin;
        }
        $invo_id = $db->insert('invo',{
            invo_type => 'spon',
            invo_create_ts => $invo_create_ts,
            invo_amount => $sum,
        })->last_insert_id;
        for my $rec (@$ivdata) {
            $db->update('spon',{
                spon_invo => $invo_id,
            },{
                spon_id => $rec->{spon_id}
            });
        }
        $tx->commit if $tx;
    } else {
        $invo_create_ts = $self->db->select('invo','invo_create_ts',{
            invo_id => $invo_id
        })->hash->{invo_create_ts};
        # make sure the sum is up to date
        $self->db->update('invo',{
            invo_amount => $sum
        },{
            invo_id => $invo_id
        });
    }

    my $iv1 = $ivdata->[0];
    my $addr = $iv1->{spon_postaladdress} ||
        $iv1->{spon_name} ||
        $iv1->{spon_email};

    if ($addr =~ m/^.+\s\d+\S*\r?\n/){
        $addr = $iv1->{spon_name}."\n".$addr;
    }
    $addr =~ s/(\s*[\r\n]\s*)+/\n/g;
    $addr =~ s/[\r\n\s]+$//;
    $addr =~ s/^[\r\n\s]+//;
    $self->template(
        $self->app->lngTmpl('invoice-sponsor',
            ext=>'tex',
            lng=>$iv1->{spon_lang},
            tag=>$iv1->{evnt_tag}
        )
    );
    return {
        date => localtime($invo_create_ts)->strftime(trm('%d.%m.%Y')),
        lng => $iv1->{spon_lang},
        tag => $iv1->{evnt_tag},
        payGoal => localtime($invo_create_ts+30*24*3600)->strftime(trm('%d.%m.%Y')),
        evnt => $iv1->{evnt_name},
        evnt_url => $iv1->{evnt_url},
        evnt_tag => $iv1->{evnt_tag},
        ivId => $invo_id,
        email => $iv1->{spon_email},
        name => $iv1->{spon_name} || $iv1->{spon_email},
        address => $addr,
        amount => $sum,
        parts => $ivdata,

        ref => ('0' x (26 - length($invo_id)))
            . $invo_id.$self->esrChecksum($invo_id)
    };
};

1;
