package O2hSrv::Model::ShirtLabel;
use Mojo::Base 'O2hSrv::Model::Pdf',-signatures;

use Mojo::Util qw(dumper);

=head1 NAME

O2hSrv::Model::ShirtLabel - shirt pickup labels on Avery Zweckform 3422 sheets

=head1 DESCRIPTION

Renders one label per shirt order onto A4 sheets of Avery Zweckform 3422
universal labels (70 x 35 mm, 3 columns x 8 rows = 24 labels per sheet).

=cut

# the default note printed on orders placed after the cutoff date
our $DEFAULT_NOTE = 'Nach dem 10.9 bestellt. '
    . 'Shirt ab 8.10 bei O+P am Aarweg 15 abholbereit';

# labels per sheet, kept in sync with templates/shirtlabel.tex.ep
our $PER_SHEET = 24;

has template => 'shirtlabel';

# ISO date (YYYY-MM-DD); orders created after it get the note line
has 'cutoff';

has note => $DEFAULT_NOTE;

# number of label slots to leave blank, for reusing a part-used sheet
has skip => 0;

# printer calibration offsets in mm
has xoff => 0;
has yoff => 0;

# draw the label outlines, for a test print on plain paper
has grid => 0;

has args => sub ($self) {
    my $ev = $self->app->evntId;
    my $labels = $self->db->query(<<'SQL_END',$ev)->hashes->to_array;
SELECT part_snr,
       part_given,
       part_family,
       shirt_name,
       strftime('%Y-%m-%d %H:%M', part_create_ts, 'unixepoch', 'localtime') AS create_ts,
       strftime('%Y-%m-%d', part_create_ts, 'unixepoch', 'localtime') AS create_date
FROM part
JOIN shirt ON part_shirt = shirt_id
WHERE part_evnt = ?
AND part_cancellation_ts IS NULL
ORDER BY part_create_ts
SQL_END
    my $cutoff = $self->cutoff;
    for my $label (@$labels) {
        $label->{note} = ($cutoff and $label->{create_date} gt $cutoff)
            ? $self->note : '';
    }
    return {
        labels => $labels,
        skip   => $self->skip,
        xoff   => $self->xoff,
        yoff   => $self->yoff,
        grid   => $self->grid,
    };
};

1;
