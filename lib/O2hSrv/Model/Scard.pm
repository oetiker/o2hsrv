package O2hSrv::Model::Scard;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);
use CallBackery::Exception qw(mkerror);
use CallBackery::Translate qw(trm);
use Time::Piece;

has 'lapkm';
has args => sub ($self) {
    my $ev = $self->app->evntId;
    if ($self->lapkm){
       my $rec = $self->db->query(<<'SQL_END',$ev)->hash;
SELECT *
FROM evnt
WHERE evnt_id = ?
SQL_END
       return {
         parts => [
             {
                  evnt_name => $rec->{evnt_name},
                  evnt_lap_km => $self->lapkm,
                  part_snr => '',
                  part_given => 'Startnummer:',
                  part_family => ''
             }
          ]
       }
    }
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
