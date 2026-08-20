package O2hSrv::GuiPlugin::LapCount;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
use DBI qw(:sql_types);

=head1 NAME

O2hSrv::GuiPlugin::LapCount - LapEntryForm

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::EvntForm;

=head1 DESCRIPTION

The Location Edit Form

=cut

has checkAccess => sub {
    my $self = shift;
    return $self->user->may('admin');
};

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

sub db {
    shift->user->mojoSqlDb;
}


=head2 formCfg

Returns a Configuration Structure for the Location Entry Form.

=cut



has formCfg => sub ($self) {
    return [
        {
            label => trm('Lap Editor'),
            widget => 'header',
            note => trm('<p>Format: [StartNummer]-[Runden] / [StartNummer]-[Distanz]km</p><p>Space oder Newline zur Trennung der Einträge. Kein Update wenn Eintrag schon existiert. Ausrufezeichen um Update zu forcieren (SNR-LAPS<b>!</b>).</p>')
        },
        {
            key => 'laps',
            label => '',
            widget => 'textArea',
            set => {
                height => 800,
                placeholder => "1-15 2-22.3km 33-12 123-3\n55-23\n56-44\n123-33",
            }
        },
    ];
};

has actionCfg => sub ($self) {
     my $handler = sub {
        my $self = shift;
        my @laps = split /\s+/, shift->{laps};
        my $evntId = $self->app->evntId;
        for my $lap (@laps) {
            if ($lap =~ /^(\d+)-(\d+)(!?)$/){
                my $snr = $1;
                my $cnt = $2;
                my $frc = $3;
                $self->log->debug("$snr $cnt $frc");
                $self->db->update('part',{
                    part_lapcount => $cnt,
                },
                {
                    part_evnt => $evntId,
                    part_snr => $snr,
                    $frc ? () : (
                        part_lapcount => undef,
                    )
                });
            }
            elsif ($lap =~ /^(\d+)-(\d+(:?\.\d+)?)km(!?)$/){
                my $snr = $1;
                my $cnt = $2;
                my $frc = $3;
                $self->log->debug("$snr $cnt $frc");
                $self->db->update('part',{
                    part_distance_km => $cnt,
                    part_lapcount => undef,
                },
                {
                    part_evnt => $evntId,
                    part_snr => $snr,
                    $frc ? () : (
                        part_distance_km => undef,
                    )
                });
            };

        }
        return {
            action => 'dataSaved',
        };
    };

    return [
        {
            label => trm('Sync'),
            action => 'submit',
            key => 'sync',
            actionHandler => $handler
        }
    ];
};

sub getAllFieldValues ($self,$args,$currentForm,$options) {
    my $data ='';
    my $evntId = $self->app->evntId;
    for my $lap (split /\s+/, $currentForm->{currentFormData}{laps} // ''){
        my $snr;
        my $cnt;
        my $km;
        if ($lap =~ /^[^\d]*(\d+)-(\d+)!?$/){
            $snr = $1;
            $cnt = $2;
        }
        if ($lap =~ /^[^\d]*(\d+)-(\d+(:?\.\d+)?)km!?$/){
            $snr = $1;
            $km = $2;
        }
        if ($snr){    
            my $match = $self->db->select('part',undef,{
                part_snr => $snr,
                part_evnt => $evntId,
            })->hash;
            if ($match){
                my $laps = $match->{part_lapcount};
                if ($cnt and $laps eq $cnt){
                    $data .= "✓-$snr-$cnt\n";
                    next;
                }
                my $dist = $match->{part_distance_km};
                if ($km and $dist eq $km){
                    $data .= "✓-$snr-${km}km\n";
                    next;
                }
                $data .= "✗-$snr-???\n";
                next;
            }
            $data .= "?-$snr-$cnt\n";
            next;
        }
        $data .= "$lap\n";
    }
    return { laps => $data};
}


1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
