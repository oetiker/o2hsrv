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
has description => "send out mail to newly enrolled participants\n";
has usage       => <<"EOF";
usage: $0 remails [option]

  --verbose
  --dry-run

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
    GetOptionsFromArray \@args, \%opt,qw(help verbose dry-run reminder=s) or exit 1;
    my $sponInvo = shift @args;

    $app->log->level($opt{verbose} ? 'debug' : 'info');

    if ($opt{help})     { die $self->usage }
    my $ivs;
    if ($opt{reminder}){
        my $ivs = $self->db->query(<<SQL,$opt{reminder})->hashes
        SELECT spon_id,evnt.*
        FROM spon
        JOIN part ON spon_part = part_id
        JOIN evnt ON part_evnt = evnt_id
        WHERE evnt_tag = ?
        AND spon_invo NOT IN (SELECT camt54_invo FROM camt54)
        GROUP BY spon_invo
SQL
        ->map( sub {
          $self->sendInvoice($_->{spon_id},$_,'spon-reminder');  
        });
        exit 0;
    }
    if ($sponInvo) {
        my $ivs = $self->db->query(<<SQL,$sponInvo)->hashes
        SELECT spon_id,evnt.*
        FROM spon
        JOIN part ON spon_part = part_id
        JOIN evnt ON part_evnt = evnt_id
        WHERE spon_invo = ?
        AND spon_invo NOT IN (SELECT camt54_invo FROM camt54)
        GROUP BY spon_invo
SQL
        ->map( sub {
          $self->app->log->debug(
               "Mailing #$sponInvo => $_->{spon_name} $_->{spon_email}");
          $self->sendInvoice($_->{spon_id},$_);  
        });
        exit 0;
    } else {
       $self->db->query(<<'SQL_END',time)->hashes
SELECT spon.*,evnt.*
FROM spon
JOIN part ON spon_part = part_id
JOIN evnt ON part_evnt = evnt_id
WHERE evnt_start_last_ts + evnt_duration_s < CAST(? AS INTEGER)
    AND spon_confirmed_ts > 0
    AND (spon_fix > 0 OR spon_pkm > 0)
    AND spon_invo IS NULL
ORDER BY spon_email;
SQL_END
        ->map(sub {
            # make sure we have not already created that invoice
            return if $self->db->select('spon',undef,{
                spon_invo => { '!=' => undef},
                spon_id => $_->{spon_id}}
            )->hash;
            $self->sendInvoice($_->{spon_id},$_);
        });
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
    return if $opt{'dry-run'};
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
        to => $args->{email},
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

=head1 NAME

dbcleaner - database cleanup and info mail process

=head1 SYNOPSIS

hin-cred-mgr.pl B<dbcleanup> [--verbose] [--cron]

=head1 DESCRIPTION

Cleanup Tokens, Mappings, Session AcSrvKeys; send token info and token pre cleanup mails.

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
