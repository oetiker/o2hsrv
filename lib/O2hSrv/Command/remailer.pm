package O2hSrv::Command::remailer;

use Mojo::Base 'Mojolicious::Command';
use Getopt::Long qw(GetOptionsFromArray :config no_auto_abbrev no_ignore_case);
use Pod::Usage;
use Mojo::File;
use O2hSrv::GuiPlugin::PartForm;

has description => "send out mail to newly enrolled participants\n";
has usage       => <<"EOF";
usage: $0 remails [option]

  --verbose

EOF

use vars qw(%opt);

# caching variables
my %opt;

sub run {
    my ($self, @args) = @_;
    my $app = $self->app;

    GetOptionsFromArray \@args, \%opt,qw(help verbose) or exit 1;

    $app->log->level($opt{verbose} ? 'debug' : 'info');

    if ($opt{help})     { die $self->usage }
    my $pf = O2hSrv::GuiPlugin::PartForm->new(
      app => $app
    );
    my $db = $app->database->sql->db;
    $db->select('part','part_id',{
       part_invo => undef,
       -or => [
         part_enroller => { '!=' => undef },
         part_email => { '!=' => undef },
       ]
    })->hashes->map(sub {
       $self->app->log->debug("Mailing $_->{part_id}");
       $pf->confirmMail($_->{part_id});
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
