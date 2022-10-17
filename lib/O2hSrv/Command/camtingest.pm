package O2hSrv::Command::camtingest;

use Mojo::Base 'Mojolicious::Command', -signatures;
use Getopt::Long qw(GetOptionsFromArray :config no_auto_abbrev no_ignore_case);
use Pod::Usage;
use Mojo::File;
use Mojo::Util qw(dumper);
use O2hSrv::Model::Camt54;
use O2hSrv::Model::Email;
use File::Basename;
use Net::SFTP::Foreign;
use Syntax::Keyword::Try;

has description => "ingest camt.054 files";
has usage       => <<"EOF";
usage: $0 camtingest [option]

  --verbose

EOF

use vars qw(%opt);

# caching variables
my %opt;

has log => sub ($self) {
    $self->app->log;
};

sub mailer ($self,$evnt) {
    O2hSrv::Model::Email->new( evnt=>$evnt,app=> $self->app, log=>$self->log );
}

has cfg => sub ($self) {
    $self->app->config->cfgHash->{BACKEND};
};

has sftp => sub ($self) {
    Net::SFTP::Foreign->new($self->cfg->{camthost}, autodie=>1);
};
has inbox => sub ($self) {
    $self->cfg->{camtroot}.'/inbox';
};

sub run  ($self, @args)  {
    GetOptionsFromArray \@args, \%opt,qw(help verbose) or exit 1;
    $self->log->level($opt{verbose} ? 'debug' : 'info');
    $self->fetch;
    for my $camtFile (glob $self->inbox.'/camt.054*.xml'){
        next if -f $camtFile.'.ok';
        $self->ingest($camtFile);
    }
}

sub ingest ($self,$camtFile) {
    $self->log->debug("Ingesting $camtFile");
    if ($self->cfg->{camtskiprx} and $camtFile =~ $self->cfg->{camtskiprx}) {
        $self->log->debug("Skipping $camtFile (matching camtskiprx)");
        return;
    }
    my $recs = O2hSrv::Model::Camt54->new(input=>$camtFile)->transactions;
    my $db = $self->app->database->sql->db;
    my $tx = $db->begin;
    for my $rec (@$recs) {
        if ($db->select('invo',undef,{invo_id => $rec->{camt54_invo}})->hash){
            try {
                $db->insert('camt54',$rec);            
                next;
            } catch ($error) {
                $self->log->error("failed to insert $error (see inbox for details)");
            }
        }
        # dump instead
        Mojo::File->new($camtFile.'.'.$rec->{camt54_ref})->spurt(dumper $rec);
    }
    for my $rec (@$recs) {
        my $data = $db->query(<<SQL_END,$rec->{camt54_ref})->hash;
    SELECT
        camt54.*,
        pp.*,
        invo.*,
        spon.*,
        evnt.*,
        pe.part_given AS enroller_given,
        pe.part_family AS enroller_family,
        pe.part_email AS enroller_email
    FROM camt54
    JOIN invo ON camt54_invo = invo_id
    LEFT JOIN part AS pp ON pp.part_invo = invo_id or pp.part_finv = invo_id
    LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
    LEFT JOIN spon ON spon_invo = invo_id
    LEFT JOIN part AS sp ON sp.part_id = spon_part
    LEFT JOIN evnt ON (pp.part_evnt = evnt_id OR sp.part_evnt = evnt_id)
    WHERE camt54_ref = ?
    LIMIT 1;
SQL_END
        if (not $data) {
            $self->log->error("SKIPPING No Invoice found for ".dumper($rec));
            next;
        }
        $self->mailer($data)->sendMail({
            to => $data->{enroller_email}
                 || $data->{part_email}
                 || $data->{spon_email},
            template => $self->app->lngTmpl('payment',
            ext=>'email',
            lng=>$data->{spon_lang} // 'de',
            tag=>$data->{evnt_tag}
        ),
            args => $data
        });
    }
    open my $fh,">",$camtFile.'.ok';
    close $fh;
    $tx->commit;
}

sub fetch ($self) {
    $self->sftp->find('/',
        wanted => sub {
            my $src = $_[1]->{filename};
            my ($name,$path,$suffix) = fileparse($src,'xml','v11');
            my $perm = $_[1]->{a}{perm};
            my $dest = $self->inbox.'/'.$name.$suffix;
            if ($perm & 0100000 and not -f $dest){
                $self->sftp->get($src,$dest,umask=>022,atomic=>1,cleanup=>1);
                $self->log->debug("fetch $src");
            }
            return;
        }
    );
}

1;



__END__

=head1 NAME

camtingest -  download and process camt.54 Reports and send out thank you mails

=head1 SYNOPSIS

o2hsrv.pl camtingest

=head1 DESCRIPTION

ingest camt.54 payment notifications and send out thankyou mails to people who paid.

=head1 COPYRIGHT

Copyright (c) 2020 Tobias Oetiker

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
