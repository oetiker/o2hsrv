package O2hSrv::GuiPlugin::SponsorForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper sha1_bytes b64_encode);
use Time::Piece;
use O2hSrv::Model::Email;

=head1 NAME

O2hSrv::GuiPlugin::SponsorForm - Room Edit Form

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::SponsorForm;

=head1 DESCRIPTION

The Location Edit Form

=cut


has checkAccess => sub {
    my $self = shift;
    return 0 if $self->user->userId eq '__ROOT';
    return 1 if $self->user->partId or $self->user->may('admin');
};


sub mailer ($self,$evnt) {
    O2hSrv::Model::Email->new( evnt=>$evnt,app=> $self->app, log=>$self->log );
}

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

has db => sub ($self) {
    $self->app->database->sql->db;
};



my %langMap = (
    'fr' => trm('French'),
    'tr' => trm('Turkish'),
    'de' => trm('German'),
    'en' => trm('English'),
);

has sponLang => sub ($self) {
    my @evntLangs = @{$self->app->evntLangs};
    if (scalar @evntLangs == 1) {
        return {
            key => 'spon_lang',
            widget => 'hiddenText',
            label => trm('Language'),
        }
    }
    return {
            key => 'spon_lang',
            label => trm('Language'),
            widget => 'selectBox',
            cfg => {
                structure => [
                    {
                        key => undef, title => trm('Select Language')
                    }, (map {
                        { key => $_, title => $langMap{$_} }
                    } @evntLangs)
                ]
            },
            validator => sub ($value,$fieldName,$form) {
                return trm("Please decide on your Sponsors Language")
                    unless $value;
                return;
            }
        }
};

=head2 formCfg

Returns a Configuration Structure for the Location Entry Form.

=cut


has formCfg => sub {
    my $self = shift;
    my $db = $self->db;

    return [
        $self->config->{type} eq 'edit' ? {
            key => 'spon_id',
            label => trm('Id'),
            widget => 'hiddenText',
        } : (),
        {
            key => 'spon_part',
            label => trm('Part'),
            widget => 'hiddenText',
        },
        {
            key => 'spon_name',
            label => trm('Name'),
            widget => 'text',
            set => {
                required => true,
            }
        },
        $self->sponLang,
        {
            key => 'spon_fix',
            label => trm('Betrag fix (CHF)'),
            widget => 'text',
        },
        {
            key => 'spon_pkm',
            label => trm('Betrag pro km (CHF)'),
            widget => 'text',
        },
        {
            widget => 'header',
            label => trm('Sponsor Contact EMail'),
            key => 'step1a',
            note => trm('When you save this form, we will send email to your sponsor, asking for confirmation of the sponsorship. There will be a link in the email message the sponsor can click to confirm the sponsorship. If your sponsor has no email or you want to collect the sponsorship money in person. Act as a proxy and enter your own email address here.'),
        },
        {
            key => 'spon_email',
            label => trm('Email'),
            widget => 'text',
            set => {
                required => true,
            },
            validator => sub ($value,$fieldName,$form) {
                return trm("bitte email in der form aaaa\@bbb.ccc erfassen")
                    unless $value =~ /^\s*[a-zA-Z0-9.!#$%&'*+\/=?^_`{|}~-]+\@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)*\s*$/;
                return "";            
            }
        },
        {
            widget => 'header',
            label => trm('Custom Address for Invoice'),
            key => 'step1b',
            note => trm('After the event, we will send an invoice to your Sponsor. We will be sending the invoice by eMail, normally it will just have the name of your sponsor printed on. But as some companies require an exact address you can use this field to specify it.'),
        },
        {
            key => 'spon_postaladdress',
            label => trm('Address'),
            widget => 'textArea',
            set => {
                minimalLineHeight => 5,
                placeholder => trm("Dr. Peter Marx\nDirector\nBig Company\nRichstreet 1\n3994 Wealthwil")
            },
        },

    ];
};

sub superTrim ($string) {
    return undef unless defined $string;
    $string =~ s/^\s+//;
    $string =~ s/\s+$//;
    $string =~ s/\s+/ /g;
    return $string;
}

has actionCfg => sub {
    my $self = shift;
    my $type = $self->config->{type} // 'add';

    my $handler = sub {
        my $self = shift;
        my $args = shift;
        my %metaInfo;
        my $partId = $args->{spon_part};
        die mkerror(3884,trm("Access denied"))
            if not $self->user->mayIEditPart($partId);
        my $fieldMap = { map {
            "spon_".$_ => $args->{"spon_".$_}
            } qw(part email lang name postaladdress fix pkm)
        };
        for (qw(fix pkm)) {
            $fieldMap->{"spon_".$_} =~ s/,/./g; 
            $fieldMap->{"spon_".$_} = 0+($fieldMap->{"spon_".$_}||0);
        }
        die mkerror(3842,trm("The sponsor amount is missing."))
            unless $fieldMap->{spon_fix} > 0 or $fieldMap->{spon_pkm} > 0;
    
        # input cleanup
        for (qw(email name)) {
            $fieldMap->{"spon_".$_} = superTrim($fieldMap->{"spon_".$_});
        }
        $fieldMap->{spon_email} = lc $fieldMap->{spon_email};
        for (qw(postaladdress)) {
            $fieldMap->{"spon_".$_} =~ s/\s+$//g;
            $fieldMap->{"spon_".$_} =~ s/^\s+//g;
            $fieldMap->{"spon_".$_} =~ s/\s*\r?\n\s*/\n/g;
            $fieldMap->{"spon_".$_} =~ s/\n\n+/\n/g;
        }
        if ($type eq 'add') {
            $fieldMap->{spon_created_ts} = time;
            $args->{spon_id} = $self->db->insert('spon',$fieldMap)->last_insert_id;
        }
        else {
            delete $fieldMap->{spon_part};
            $fieldMap->{spon_confirmed_ts} = undef;
            my $db = $self->db; # we must use the same connection!
            $db->update('spon', $fieldMap,{
                spon_id => $args->{spon_id},
                spon_part => $args->{spon_part},
                spon_refused_ts => undef,
                spon_invo => undef,
            });
            die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
        }
        $self->sendVerificationMail($args->{spon_id});
        return {
            action => 'dataSaved',
            metaInfo => { spon_id => $args->{spon_id} },
        };
    };

    return [
        {
            label => $type eq 'edit'
               ? trm('Save Changes')
               : trm('Add Sponsor'),
            action => 'submitVerify',
            question => trm('Note that we will send email to your sponsor, asking for confirmation of the amount if you continue now.'),
            key => 'save',
            actionHandler => $handler
        }
    ];
};

has grammar => sub {
    my $self = shift;
    $self->mergeGrammar(
        $self->SUPER::grammar,
        {
            _vars => [ qw(type) ],
            type => {
                _doc => 'type of form to show: edit, add',
                _re => '(edit|add)'
            }
        },
    );
};

sub getAllFieldValues {
    my $self = shift;
    my $args = shift;
    return {
        spon_part => $args->{part_id},
        spon_lang => $self->app->evntLangs->[0],
    } if $self->config->{type} ne 'edit';

    my $id = $args->{selection}{spon_id};
    return {} unless $id;

    my $db = $self->db;
    my $data = $db->select('spon','*',
        ,{spon_id => $id})->hash;
    return $data;
}

sub sendVerificationMail ($self,$spon_id,$transport_old=undef) {
    $self->log->debug("Sending mail for $spon_id");
    my $data = $self->db->query(<<'SQL_END',$spon_id)->hash;
SELECT
    spon_name,
    spon_lang,
    spon_email,
    evnt.*,
    evnt_start_official_ts,
    spon_confirmed_ts,
    transport_name,
    pp.part_given || ' ' || pp.part_family AS part_name,
    spon_fix, spon_pkm,
    pp.part_email AS part_email,
    pe.part_email AS enro_email
FROM spon
JOIN part AS pp ON spon_part = pp.part_id
JOIN evnt ON pp.part_evnt = evnt_id
LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
LEFT JOIN transport ON pp.part_transport = transport_id
WHERE spon_id = ?
SQL_END
    if ($data->{spon_confirmed_ts}) {
        $self->log->debug("Resetting spon confirmation");
        $self->db->update('spon',{
           spon_confirmed_ts => undef 
        }, {
           spon_id => $spon_id
        });
    }
    $data->{evnt_date} =
        localtime($data->{evnt_start_official_ts})->strftime("%d.%m.%Y");

    $data->{url} = $self->app->config->cfgHash->{BACKEND}{base_url}
        . "/REST/v1/sc/${spon_id}/"
        . $self->sponToken($spon_id);
    # $self->log->debug(dumper $data);
    $data->{transport_old} = $transport_old;
    $self->mailer($data)->sendMail({
        to => $data->{spon_email},
        template => $self->controller->lngTmpl($transport_old ? 'spontrchange' : 'sponcheck',ext=>'email',lng=>$data->{spon_lang}),
        args => $data
    });
    $self->db->update('spon',{
        spon_emailed_ts => time
    },{
        spon_id => $spon_id
    });
}

sub sponToken ($self,$spon_id) {
    my $code = b64_encode(
        sha1_bytes(
            $self->app->secrets->[0].$spon_id
        ),''
    );
    $code =~ s{[^a-zA-Z0-9]}{}g;
    return $code;
}

1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
