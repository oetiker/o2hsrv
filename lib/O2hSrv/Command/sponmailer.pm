package O2hSrv::Command::sponmailer;

use Mojo::Base 'Mojolicious::Command', -signatures;
use Getopt::Long qw(GetOptionsFromArray :config no_auto_abbrev no_ignore_case);
use Pod::Usage;
use Mojo::File;
use Mojo::Collection;
use O2hSrv::Model::InvoiceSponsor;
use O2hSrv::Model::Email;
use Mojo::Util qw(dumper);
use Time::Piece;
has description => "send out pending invoices\n";
has usage       => <<"EOF";

usage: $0 sponmailer [options] {event-tag} {invoice|reminder|resend}

  --dry-run
  --dry-to=email
  --filter-sponsor=email
  --filter-invoice=id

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

sub run ($self,@args) {
    my $app = $self->app;
    GetOptionsFromArray \@args, \%opt,qw(help dry-run dry-to=s filter-sponsor=s filter-invoice=s) or exit 1;
    my $evnt = (shift @args) // '---';
    my $action = (shift @args) // '---';

    if ($action !~ /^(invoice|reminder|resend)$/) {
        say "choose invoice, resend or reminder mode";
        die $self->usage;
    }
    die "Can't use dry-to without dry-run\n" if $opt{'dry-to'} and not $opt{'dry-run'};

    $app->log->level('debug');

    if ($opt{help})     { die $self->usage }

    my $ivs;
    my $tx;
    if ($opt{'dry-run'}) {
        $tx = $self->db->begin;
    }
    if ($action eq 'reminder' or $action eq 'resend'){
        $self->db->select([
            'spon',
            [ 'part', part_id => 'spon_part' ],
            [ 'evnt', evnt_id => 'part.part_evnt' ]
        ],['spon_id','evnt.*'],{
             evnt_tag => $evnt,
             $opt{'filter-sponsor'} 
                ? ( spon_email => $opt{'filter-sponsor'}) : (),
             $opt{'filter-invoice'}
                ? ( spon_invo => $opt{'filter-invoice'}) : (),
             $action eq 'reminder' 
                ? ( spon_invo => { 
                    -not_in => \'SELECT camt54_invo FROM camt54' } ) : ()
         },{
             group_by => [qw(spon_invo)]
         })->hashes
        ->map( sub {
          $self->log->debug("Sending Invoice for $_->{spon_id}");
          $self->sendInvoice($_->{spon_id},$_,
            $action eq 'reminder' ? ('spon-reminder'):());  
        });
        exit 0;
    }
    elsif ($action eq 'invoice') {
        $self->db->select([
            'spon',
            [ 'part', part_id => 'spon_part'],
            [ 'evnt', evnt_id => 'part.part_evnt' ]
         ],['spon_id','evnt.*'],{ -and => [
                    evnt_tag => $evnt,
                    $opt{'filter-sponsor'} 
                        ? ( spon_email => $opt{'filter-sponsor'}) : (),
                    -bool => \['evnt_start_last_ts + evnt_duration_s  < CAST(? AS INTEGER)',time],
                    -bool => \'spon_confirmed_ts > 0',
                    -or => [
                        -bool => \'spon_fix > 0',
                        -bool => \'spon_pkm > 0'
                    ],
                 ],
                 spon_invo => undef
         }
         ,{
             order_by => [qw(spon_email)]
         })->hashes
        ->map(sub {
            # make sure we have not already created that invoice
            return if $self->db->select('spon',undef,{
                spon_invo => { '!=' => undef},
                spon_id => $_->{spon_id}}
            )->hash;
            $self->sendInvoice($_->{spon_id},$_);
        });
    }
    else {
        die "Unknown Action";
    }
}

sub mailer ($self,$evnt) {
    O2hSrv::Model::Email->new( evnt=>$evnt,app=> $self->app, log=>$self->log );
}

my $chf = 0;
sub sendInvoice ($self,$sponId,$evnt,$tmpl='spon') {
    my $db = $self->db;
    my $iv = O2hSrv::Model::InvoiceSponsor->new(
        app => $self->app,
        log => $self->log,
        sponId => $sponId,
        db => $db,
    );
    my $args = $iv->args  or do {
        $self->log->error("No Invoice for spon $sponId");
        return;
    };

    $self->log->debug(sprintf("%5d %-50s %2d %8.2f %10.2f",
        $args->{ivId},
        $args->{name}.' <'.$args->{email}.'>',
        scalar @{$args->{parts}},
        $args->{amount},
        $chf += $args->{amount},
    ));
    return if $opt{'dry-run'} and not $opt{'dry-to'};
    my $pdf = $iv->getPdf;
    my @attachements = {
            attributes => {
                name => localtime->strftime(
                    'sponsor-'.$sponId.'-%Y-%m-%d-%H-%M-%S.pdf'),
                content_type => "application/pdf",
                encoding => 'base64'
            },
            body => $pdf
        };
    #$self->log->debug(dumper $args) if $opt{verbose};
    $self->mailer($evnt)->sendMail({
        #to => 'tobi+spon@oetiker.ch',
        to => $opt{'dry-to'} // $args->{email},
        template => $self->app->lngTmpl($tmpl,
            ext=>'email',
            lng=>$args->{lng},
            tag=>$args->{tag}
        ),
        args => $args,
        attachements => \@attachements,
    });
}

1;

__END__

=head1 COPYRIGHT

Copyright (c) 2019- by OETIKER+PARTNER AG. All rights reserved.

=head1 LICENSE

This program is free software; you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation; either version 2 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program; if not, write to the Free Software
Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>
S<Fritz Zaucker E<lt>fritz.zaucker@oetiker.chE<gt>>

=head1 HISTORY

 2019-02-21 to Initial
 2020-04-07 fz Add tokenInfo mails

=cut
