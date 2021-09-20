package O2hSrv::Model::Scard;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;

has args => sub ($self) {
    my $ev = $self->app->evntId;
    my $recs = $self->db->query(<<'SQL_END',$ev)->hashes->to_array;
SELECT *
FROM partview
JOIN evnt ON part_evnt = evnt_id
WHERE part_evnt = ?
AND transport_scard
ORDER BY CAST(part_snr AS INTEGER)
SQL_END
    return { parts => $recs };
};


1;
