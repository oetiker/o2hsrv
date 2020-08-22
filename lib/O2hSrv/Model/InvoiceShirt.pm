package O2hSrv::Model::InvoiceShirt;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;
use O2hSrv::Model::Email;

has template => 'invoice-shirt';

has partId => sub ($self) {
    die "partId must be configured";
};

has args => sub ($self) {
    my $rec = $self->db->query(<<SQL_END,$self->partId)->hash;
SELECT
    part_id,
    part_given,
    part_email,
    part_family,
    part_shirt_address,
    shirt_name,
    shirt_price,
    evnt_name,
    invo.*
FROM
    part
JOIN evnt ON part_evnt = evnt_id
JOIN shirt ON part_shirt = shirt_id
LEFT JOIN invo ON part_invo = invo_id
WHERE part_id = ?
SQL_END

    if ($rec->{invo_storno_ts} or $rec->{invo_replaced_by_invo}) {
        die "invalidated invoice encounterd";
    }

    if (not $rec->{invo_id} and $rec->{shirt_price}) {
        $rec->{invo_create_ts} = time;
        my $db = $self->db;
        my $tx = $db->begin;
        $rec->{invo_id} = $self->db->insert('invo',{
            invo_type => 'shirt',
            invo_create_ts => $rec->{invo_create_ts}
        })->last_insert_id;
        $db->update('part',{
            part_invo => $rec->{invo_id},
        },{
            part_id => $self->partId
        });
        $tx->commit;
    }
    $rec->{invo_create_ts} = localtime($rec->{invo_create_ts})->strftime("%d.%m.%Y");
    $rec->{part_shirt_address} =~ s{\n}{\\\\}g
        if $rec->{part_shirt_address};
    my $id = $rec->{invo_id};
    my $ref = ('0' x (26 - length($id))) 
        . $id.$self->esrChecksum($id);
    $rec->{ref} = $ref;
    if ($rec->{shirt_price}){
        return $rec;
    }
    return;
};

sub esrChecksum ($self,$input) {
    my @map = ( 0, 9, 4, 6, 8, 2, 7, 1, 3, 5 );
    my $keep = 0;
    for my $number ($input =~ m/(\d)/g){
        $keep = $map[($keep+$number) % 10 ];
    }
    return ((10 - $keep) % 10);
};

1;