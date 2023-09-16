package O2hSrv::Command::distspon;

use Mojo::Base 'Mojolicious::Command', -signatures;
use Getopt::Long qw(GetOptionsFromArray :config no_auto_abbrev no_ignore_case);
use Pod::Usage;
use Mojo::File;
use Mojo::Util qw(decode);
use O2hSrv::Model::Email;

has description => "mass sponsoring\n";
has usage       => <<"EOF";
usage: $0 remails <evnt> <t,r,a,n,s> <em\@ail> <Name>  <fix> <pkm> <postaladdress-with-bs-n>

  ./o2hsrv.pl distspon x a,b,c marketing@pallas-kliniken.ch "Pallas Kliniken – Ihr Partner für gutes Sehen und gutes Aussehen" 0 1 'Pallas Kliniken\nLouis Giroud-Strasse 20/26\n4600 Olten' 

EOF

use vars qw(%opt);

# caching variables
my %opt;

has db => sub ($self) {
    $self->app->database->sql->db;
};

has log => sub ($self) {
    $self->app->log;
};

sub mailer ($self,$evnt) {
    O2hSrv::Model::Email->new( evnt=>$evnt,app=> $self->app, log=>$self->log );
}

sub run {
    my ($self, @args) = @_;
    my $app = $self->app;
    my $db = $app->database->sql->db;
    GetOptionsFromArray \@args, \%opt,qw(help) or exit 1;
    if ($opt{help})     { die $self->usage }

    my $evnt = $args[0];
    if (not $evnt or $evnt !~ /^\d+$/) {
        say "\nPick an event";
        $db->select('evnt')->hashes->map(sub {
            say $_->{evnt_id}, " ", $_->{evnt_name};
        });
        die $self->usage;
    }
    my @transport = split /\s*,\s*/, $args[1]//'';
    if (not @transport) {
        say "\nPick a list of transports";
        $db->select('transport',undef,{
            transport_evnt => $evnt
        })->hashes->map(sub {
            say $_->{transport_id}, " ", $_->{transport_name};
        });
    }
    my $email = $args[2] // '';
    my $name = decode('utf8',$args[3] //  '');
    my $fix = $args[4] // 0;
    my $pkm = $args[5] // 0;
    my $postaladdress = decode('utf8',$args[6] // ''); $postaladdress =~ s/\\n/\n/g;

    my $evnt_name = $db->select('evnt',undef, { evnt_id => $evnt })->hash->{evnt_name};
    my $transports = $db->select('transport',undef, {
        transport_evnt => $evnt,
        transport_id => [ -in => @transport ]
    })->hashes
      ->map(sub { return $_->{transport_name}})->join(", ");
    print <<"EOF";
\nTask
----------------------
evnt: $evnt_name
transports: $transports
email: $email
name: $name
fix: $fix
pkm: $pkm
postal address:
$postaladdress
EOF
    die $self->usage if $#args != 6;
    $| = 0; # unbuffered output
    print "Type 'yes' to continue ";
    exit 1 unless <STDIN> =~ /^yes$/i;

    my $parts = $db->select('part',undef,{
        part_evnt => $evnt,
        part_transport => [ -in => \@transport ],
    })->hashes;
    for my $part (@$parts) {
        if ($db->select('spon',undef, {
            spon_email => $email,
            spon_part => $part->{part_id},
        } )->hash) {
            $self->log->info("skipping $part->{part_id} already got them");
            next;
        }
        my $tx = $db->begin;
        my $spon_id = $db->insert('spon',{
            spon_name => $name,
            spon_email => $email,
            spon_part => $part->{part_id},
            spon_lang => 'de',
            spon_created_ts => time,
            spon_confirmed_ts => time,
            spon_fix => $fix,
            spon_pkm => $pkm,
        })->last_insert_id;
        my $spon = $db->select([ spon 
            => [ part => 'spon.spon_part', 'part.part_id' ] 
            => [ evnt => 'part.part_evnt', 'evnt.evnt_id']
        ],undef,{
            spon_id => $spon_id
        })->hash;
        if ($spon->{part_email}) {
            $self->mailer($spon)->sendMail({
                to => $spon->{part_email},
                template => $self->app->lngTmpl('partspon',
                    ext=>'email',lng=>'de'
                ),
                args => $spon
            });
        }
        else {
            $self->log->info("No mail to part $spon->{part_id}");
        }
        $tx->commit;
    }
}

1;

__END__

