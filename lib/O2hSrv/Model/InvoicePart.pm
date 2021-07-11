package O2hSrv::Model::InvoicePart;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;

has partId => sub ($self) {
    die "partId must be configured";
};

has invoicePending => sub ($self) {
    $self->args->{iv_fee} or $self->args->{iv_shirt};
};

has args => sub ($self) {
    my $rec = $self->db->query(<<'SQL_END',$self->partId)->hash;
SELECT
    pe.part_given AS enroller_given,
    pe.part_family AS enroller_family,
    pe.part_email AS enroller_email,
    sinvo.invo_create_ts,
    finvo.invo_create_ts AS finv_create_ts,
    shirt.*,
    pp.*,
    evnt.*,
    sex_name,
    transport.*,
    tracktok.*,
    grop_name
FROM part AS pp
JOIN evnt ON pp.part_evnt = evnt_id
JOIN sex ON pp.part_sex = sex_id
LEFT JOIN invo AS sinvo ON pp.part_invo = sinvo.invo_id
LEFT JOIN invo AS finvo ON pp.part_finv = finvo.invo_id
LEFT JOIN grop ON pp.part_grop = grop_id
LEFT JOIN shirt ON pp.part_shirt = shirt_id
LEFT JOIN transport ON pp.part_transport = transport_id
LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
LEFT JOIN tracktok ON pp.part_tracktok = tracktok_id
WHERE pp.part_id = ?
SQL_END
    for my $key (grep {/_ts$/} keys %$rec) {
        $rec->{$key."_y"} = localtime($rec->{$key})->strftime("%Y");
        $rec->{$key} = localtime($rec->{$key})->strftime("%d.%m.%Y");
    }
    if ($rec->{invo_storno_ts} or $rec->{invo_replaced_by_invo}) {
        die "invalidated invoice_id";
    }
    my @iv_type;
    my $amount = 0;
    $rec->{iv_shirt}=0;
    $rec->{iv_fee}=0;
    $rec->{tracktok_tag} //= '';
    if (not $rec->{part_finv} and $rec->{evnt_fee} and
        $rec->{evnt_fee_age} + $rec->{part_yearofbirth}
            <= $rec->{evnt_start_official_ts_y} ) {
        push @iv_type, 'fee';
        $amount += $rec->{evnt_fee};
        $rec->{iv_fee} = 1;
    }
    if (not $rec->{part_invo} and $rec->{shirt_price}){
        push @iv_type, 'shirt';
        $amount += $rec->{shirt_price};
        if ($rec->{part_shirt_address} and $rec->{evnt_shirt_postage}){
            $amount += $rec->{evnt_shirt_postage};
        }
        $rec->{iv_shirt} = 1;
    }
    $rec->{invo_create_ts} = time;
    $rec->{transport_scard} //= 0; 
    if (@iv_type){
        my $db = $self->db;
        $rec->{invo_id} = $db->insert('invo',{
            invo_type => join('+',@iv_type),
            invo_amount => $amount,
            invo_create_ts => $rec->{invo_create_ts},
        })->last_insert_id;
        $db->update('part',{
            $rec->{iv_shirt} ? ( part_invo => $rec->{invo_id}):(),
            $rec->{iv_fee} ? (part_finv => $rec->{invo_id}):(),
        },{
            part_id => $self->partId
        });
    }
    if(my $id = $rec->{invo_id}){
        my $ref = ('0' x (26 - length($id)))
            . $id.$self->esrChecksum($id);
        $rec->{ref} = $ref;
    }
    return $rec;
};


1;
