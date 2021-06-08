package O2hSrv::GuiPlugin::PartForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper hmac_sha1_sum md5_sum);
use Time::Piece;
use O2hSrv::Model::InvoiceShirt;
use O2hSrv::Model::Email;
use O2hSrv::GuiPlugin::SponsorForm;
use Crypt::ScryptKDF qw(scrypt_hash);

=head1 NAME

OktDB::GuiPlugin::PartForm - Part Edit Form

=head1 SYNOPSIS

 use OktDB::GuiPlugin::PartForm;

=head1 DESCRIPTION

The Location Edit Form

=cut

has checkAccess => sub ($self) {
    return 0 if $self->user->may('admin') 
        and $self->config->{type} eq 'selfedit';
    return 1 if $self->evntId;
    return 0;
};

has mayAnonymous => sub ($self) {
    $self->evntId ? 1 : 0;
};

has evntId => sub ($self) {
    $self->app->evntId;
};

has grammar => sub {
    my $self = shift;
    $self->mergeGrammar(
        $self->SUPER::grammar,
        {
            _vars => [ qw(type) ],
            type => {
                _doc => 'type of form to show: passwd, add, edit',
                _re => '(pwreset|enroll|selfedit|add|edit)'
            },
        },
    );
};

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

sub sponForm ($self) {
    O2hSrv::GuiPlugin::SponsorForm->new(
        controller => $self->controller,
        app => $self->app,
        log => $self->log
    );
}


sub db ($self) {
    $self->app->database->sql->db;
}

=head2 formCfg

Returns a Configuration Structure for the Location Entry Form.

=cut

has partId => sub ($self) {
    my $type = $self->config->{type};
    if ($type eq 'selfedit') {
        my $id = $self->user->partId
            or die mkerror(39458,trm("No Part Id Found"));
        return $id;
    }
    if ($type eq 'edit') {
        my $args = $self->args;
        $self->log->debug("partId ".dumper($args));
        my $id = ( $args->{selection}{part_id} // $args->{currentFormData}{part_id} // $args->{part_id} )
            or die mkerror(39458,trm("No selection Part Id Found"));
        if ($self->user->mayIEditPart($id)){
            return $id;
        }
        die mkerror(39459,trm("No Persmission to edit partId %1",$id));
    }
    return undef;
};

has gotIv => sub ($self) {
    if (my $partId = $self->partId) {
        return $self->db->select('part','part_invo',{
            part_id => $partId
        })->hash->{part_invo};
    }
    return undef;
};

has eventStarted => sub ($self) {
    my $db = $self->db;
    $db->select('evnt',undef,{
        evnt_id => $self->evntId
    })->hash->{evnt_start_first_ts} < time;
};

has shirtList => sub ($self) {
    $self->db->select(
        'shirt',[\"shirt_id AS key",\"shirt_name AS title"],{
            shirt_evnt => $self->evntId,
        },{
           order_by => { -asc => 'shirt_id' }
        }
    )->hashes;
};

has shirtAddr => sub ($self) {
    my $form = $self->formData;
    return false unless $form->{part_shirt};
    return $self->db->select('evnt','evnt_shirtaddr',{
        evnt_id => $self->evntId
    })->hash->{evnt_shirtaddr} ? true : false;
};

has transportList => sub ($self) {
    $self->db->select(
        'transport',[\"transport_id AS key",\"transport_name AS title"],{
            transport_evnt => $self->evntId,
        },{
            order_by => { -asc => 'transport_name'}
        }
    )->hashes;
};

has hideToken => sub ($self) {
    $self->db->select('evnt','evnt_hide_token',{
        evnt_id => $self->evntId
    })->hash->{evnt_hide_token}
};

has groupList => sub ($self) {
    $self->db->select(
        'grop',[\"grop_id AS key",\"grop_name AS title"],{
            grop_evnt => $self->evntId,
            -or => {
                grop_private => false,
                grop_boss => $self->user->partId,
            }
        },{
           order_by => { -asc => 'grop_name' }
        }
    )->hashes;
};

trm('Reset Password');

has formData => sub ($self) {
    my $args = $self->args || {};
    $args->{currentFormData} ||
        $args->{formData} || {};
};

has tokenFormCfg => sub ($self) {
    my $type = $self->config->{type};
    if ($type =~ /add|edit$/ ) {
        return {
            form => [],
            showEntryForm => true
        }
    };
    my $form = $self->formData;
    my $emailCheck = sub ($inemail,$fieldName=undef,$form={}) {
        my $email = lc($inemail//'');
        $email =~ s/^\s*(\S+)\s*$/$1/;
        $_[0] = $email;
        if ($email and $email !~ /^[^@\s]+@[^@\s]+$/) {
            $self->log->debug("email <$email> is invalid");
            return trm("Invalid email address")
        }
        my $match = $self->db->select('part',undef,{
            part_email => $email,
            part_evnt => $self->evntId,
        })->hash;
        if ($type eq 'pwreset'){
            if (not $match ) {
                $self->log->debug("email <$email> is unknown");
                return trm("Unknown email address");
            }
        }
        elsif ($match) {
            $self->log->debug("email <$email> is in use");
            return trm("email address in use")
        }
        return;
    };

    my $tokenCheck = sub ($token,$fieldName=undef,$form={}) {
        return trm("Invalid token")
            unless $self->checkToken($form->{email},$token);
        return;
    };

    my $passwordCheck1 = sub ($value='',$fieldName=undef,$form={}) {
        chomp($value);
        my $len = length($value);
        return trm('Passwords must be 8 chars or longer')
            if $len < 8;
        return trm('Passwords < 20 chars must contain upper- and lowercase letters')
            if $len < 20 && not ($value =~ /[a-z]/ and $value =~ /[A-Z]/);
        return trm('Passwords < 16 chars must contain upper- and lowercase letters and numbers')
            if $len < 16 && not ($value =~ /[1-9]/);
        return trm('Passwords < 12 chars must contain upper- and lowercase letters and numbers and special characters')
            if $len < 12 && not ($value =~ /[^ A-Z1-9a-z]/);
        return;
    };
    my $passwordCheck2 = sub ($value,$fieldName=undef,$form={}) {
        return trm('Passwords must match')
            if $value ne $form->{pass1};
        return;
    };
    my $emailOk = ($form->{email} and not $emailCheck->($form->{email})) 
        ? true : false;

    my $tokenOk = $tokenCheck->($form->{token},undef,$form) ? false : true;

    return {   
        showEntryForm => $tokenOk,
        form => [
            
                {
                    widget => 'header',
                    label => trm('Step 1 - eMail Address Validation'),
                    key => 'step1',
                    note => trm('Before setting your new password, you must validate your email address, enter the address and then press the [Request Token] button. Now check in your mailbox for an email with your token and enter this value into the Token field.'),
                    set => {
                        visibility => $tokenOk ? 'excluded' : 'visible'
                    }
                },
                $type eq 'resetpw' ? (
                {
                    widget => 'header',
                    label => trm('Step 2 - Set new Password'),
                    key => 'step2',
                    note => trm('Enter your new password below.'),
                    set => {
                        visibility => $tokenOk ? 'visible' : 'excluded'
                    }
                },
            ) : ({
                    widget => 'header',
                    label => trm('Step 2 - Complete the Enrolment Form'),
                    key => 'step2',
                    note => trm('Now you can fill in your enrolment information.'),
                    set => {
                        visibility => $tokenOk ? 'visible' : 'excluded'
                    }
                },
            ),
            {
                key => 'email',
                label => trm('Email Address'),
                widget => 'text',
                triggerFormReset => true,
                validator => $emailCheck,
                autocomplete => 'username',
                actionSet => {
                    sendToken => {
                        enabled => $emailOk,
                    }
                },
                set => {
                    nativeContextMenu => true,
                    required => true,
                    readOnly => $tokenOk,
                    placeholder => trm('your@email.address'),
                    liveUpdateOnRxMatch => '^\S+@\S+$'
                },
            },
            {
                key => 'token',
                label => trm('Validation Token'),
                widget => 'text',
                triggerFormReset => true,
                autocomplete => 'off',
                set => {
                    visibility => ($tokenOk or $self->hideToken) ? 'excluded' : 'visible',
                    placeholder => trm('the token is in your mailbox'),
                    nativeContextMenu => true,
                    liveUpdateOnRxMatch => '^\S{9}$'
                },
                validator => $tokenCheck,
                actionSet => {
                    $type eq 'pwreset' ? (
                    setPassword => {
                        enabled => $tokenOk,
                    }
                    ):(
                    save => {
                        enabled => $tokenOk,
                    }    
                    )
                },
            },
            {
                key => 'pass1',
                label => trm('New Password'),
                widget => 'password',
                autocomplete => 'new-password',
                # note => trm('<a target="_new" href="https://uit.stanford.edu/service/accounts/passwords/quickguide">Standford Password Policy</a>'),
                set => {
                    placeholder => trm('type your new password'),
                    nativeContextMenu => true,
                    visibility => $tokenOk ? 'visible' : 'excluded',
                    $tokenOk ? (
                        required => true
                    ):()
                },

                validator => $passwordCheck1,
            },
            {
                key => 'pass2',
                label => trm('Repeat Password'),
                widget => 'password',
                autocomplete => 'new-password',
                set => {
                    placeholder => trm('repeat the password'),
                    nativeContextMenu => true,
                    visibility => $tokenOk ? 'visible' : 'excluded',
                    $tokenOk ? (
                        required => true
                    ):()

                },
                validator => $passwordCheck2,
            },
        ]
    };
};

trm('male');
trm('female');
trm('other');

has formCfg => sub ($self) {
    my $db = $self->db;
    my $type = $self->config->{type};
    my $gotIv = eval { $self->gotIv } // 0;
    my $evntStarted = $self->eventStarted;
    my $shirts = $self->shirtList;
    my $transports = $self->transportList;
    my $groups = $self->groupList;
    my $tokenForm = $self->tokenFormCfg;
    my %visibility = (
        visibility => $tokenForm->{showEntryForm} ? 'visible' : 'excluded',
    );
    my %required = (
        $tokenForm->{showEntryForm} ? (
            required => true
        ) : ()
    );
    my $ret = [
        $type =~ /edit$/ ? ( {
            key => 'part_id',
            label => trm('PartId'),
            widget => 'text',
            set => {
                required => true,
                readOnly => true,
                nativeContextMenu => true,
            },
        }) : (),
        @{$tokenForm->{form}},
        $type eq 'pwreset' ? () : (
        {
            key => 'part_given',
            label => trm('Given Name'),
            widget => 'text',
            autocomplete => 'off',
            set => {
                %required,
                %visibility 
            },
        },
        {
            key => 'part_family',
            label => trm('Family Name'),
            widget => 'text',
            autocomplete => 'off',
            set => {
                %required,
                %visibility 
            },
        },
        {
            key => 'part_sex',
            label => trm('Sex'),
            widget => 'selectBox',
            reloadOnFormReset => false,
            set => {
                %required,
                %visibility 
            },
            cfg => {
                structure => [
                    {
                        key => undef, title => trm('Select Sex')
                    }, @{$db->select(
                        'sex',[\"sex_id AS key",\"sex_name AS title"],undef,[
                            qw(sex_name)
                        ]
                )->hashes->to_array}]
            },
            validator => sub ($value,$fieldName,$form) {
                return trm("Please decide on your gender")
                    unless $value;
                return;
           }
        },
        {
            key => 'part_yearofbirth',
            label => trm('Year of Birth'),
            widget => 'text',
            autocomplete => 'off',
            set => {
                %required,
                %visibility 
            },
            validator => sub ($value,$fieldName,$form) {
                return trm('expected year')
                    unless $value =~ s/^\s*([12]\d{3})\s*$/$1/;
                my $age = localtime->year - $value;
                return trm('too old') if $age > 106;
                return trm('too young') if $age < 0;
                return "";
            },
        },
        $groups->size ? (
        {
            key => 'part_grop',
            label => trm('Group'),
            widget => 'selectBox',
            reloadOnFormReset => false,
            cfg => {
                structure => [
                    {
                        key => undef, title => trm('Not part of a group')
                    }, @{$groups->to_array}
                ]
            },
            set => {
                %visibility 
            }
        } ) : (),
        #{
        #    key => 'part_relay',
        #    label => trm('Relay'),
        #    widget => 'checkBox',
        #    set => {
        #         label => trm('Runnig as part of Relay with others.')
        #     }
        #},
        ($type eq 'enroll' or $type eq  'selfedit') ? (
        {
            key => 'part_mailinglist',
            label => trm('Mailinglist'),
            widget => 'checkBox',
            set => {
                label => trm('Keep me informed about future events.'),
                %visibility 
            }
        }) : (),
        {
            key => 'part_publish',
            label => trm('Public'),
            widget => 'checkBox',
            set => {
                label => trm('Please publish my results.'),
                %visibility 
            },
        },
        {
            key => 'part_tracktok',
            label => trm('TrackTok Tag'),
            widget => 'text',
            autocomplete => 'off',
            triggerFormReset => true,
            set => {
                liveUpdateOnRxMatch => '^\S{4}-\S{4}$',
                placeholder => trm('Start the TrackTok App on your Mobile to find your Tag.'),
                %visibility 
            },
            validator => sub ($value,$fieldName,$form) {
                $value =~ s/^\s*(\S+)\s*$/$1/;
                my $tti = ($self->db->select('tracktok','tracktok_id',{
                        tracktok_tag => uc($value) })->hash // {})->{tracktok_id};
                return trm('Unbekannter Tag') unless $tti;
                $_[0] = $tti;
                return "";
            },
        },
        ($evntStarted ? (
         {
                widget => 'header',
                label => trm('Distanzmessung'),
                note => trm('You have two options for reporting your running distance. Either use the TrackTok App to automatically report your distance or enter the distance by hand.'),
                key => 'distance_header',
                set => {
                    %visibility 
                }
        },
        {
            key => 'token_distance',
            label => trm('TrackTok Distance'),
            autocomplete => 'off',
            widget => 'text',
            set => {
                readOnly => true,
                %visibility 
            },
        },
        {
            key => 'part_distance_km',
            label => trm('Selfreported Distance (km)'),
            widget => 'text',
            autocomplete => 'off',
            set => {
                placeholder => trm('x.y    (in Kilometer)'),
                %visibility 
            },
            validator => sub ($value,$fieldName,$form) {
                if (not $value =~ s/^\s*(\d+(?:\.\d+)?)\s*$/$1/){
                    return trm("Invalid Number");
                }
                if ($value > 44) {
                    return trm("You should try running a marathon!");
                }
                $_[0] = $value;
                return "";
            },
        }):()),
        $type =~ /edit$/ ? ( {
                widget => 'header',
                label => trm('Sponsor-Link'),
                note => trm('Ask your firends to go to the following link, to commit to sponsoring you. Click to copy!'),
                key => 'sponsor_link',
                set => {
                    %visibility 
                }
            },
            {
            key => 'spon_link',
            label => trm('SponsorLink'),
            widget => 'text',
            copyOnTap => true,

            set => {
                readOnly => true,
                nativeContextMenu => true,
                 %visibility 
            },
        },
        ) : (),
        $transports->size ? (
            $type ne 'new' ? (
            {
                widget => 'header',
                label => trm('Your Transport'),
                note => trm('If you already lined up people sponsoring you by distance, modifying your means of transport will invalidate all the relevant confirmations.'),
                key => 'transportnote',
                set => {
                    %visibility 
                }
            }):(),
            {
                key => 'part_transport',
                label => trm('Transport'),
                widget => 'selectBox',
                reloadOnFormReset => false,
                set => {
                    %required,
                    %visibility, 
                },
                cfg => {
                    structure => [
                        {
                            key => undef, title => trm('Select your Transport')
                        },
                        @{$transports->to_array}
                    ]
                },
                validator => sub ($value,$fieldName,$form) {
                    return trm("Please decide on your transport")
                        unless $value;
                    return;
                }
            },
        ):(),
        $shirts->size ? (
            {
                widget => 'header',
                label => trm('Lauf T-Shirt Order'),
                note => trm('PartForm T-Shirt Order Note'),
                key => 'shirttitle',
                set => {
                    %visibility 
                }
            },

            ($type =~ /edit$/ and $gotIv ) ? ({
                key => 'shirt_name',
                label => trm('Shirt Size'),
                widget => 'text',
                set => {
                    readOnly => true,
                    %visibility
                },
            }):(
            {
                key => 'part_shirt',
                label => trm('Shirt Size'),
                widget => 'selectBox',
                reloadOnFormReset => false,
                triggerFormReset => true,
                set => {
                    $gotIv ? ( enabled => false ):(),
                    %visibility
                },
                cfg => {
                    structure => [
                        {
                            key => undef,
                            title => trm('I need no Shirt')
                        },
                        @{$shirts->to_array}
                    ]
                },
            }),
            {
                key => 'part_shirt_address',
                label => trm('Shirt Shipping Address'),
                widget => 'textArea',
                set => {
                    readOnly => $gotIv ? true : false,
                    placeholder => "Maria Muster\nBeispielstrass 42\n3432 Example",
                    %visibility,
                    $self->shirtAddr ? ( %required ):()
                },
                validator => sub ($value,$fieldName,$form) {
                    return trm("Please proved a shipping address.")
                        if $form->{part_shirt} and not $value;
                    return;
                }
            }
       ) : (),
        ) # not pwreset
    ];
    # $self->log->debug(dumper $ret);
    return $ret;
};

has actionCfg => sub {
    my $self = shift;
    my $type = $self->config->{type};

    my $handler = sub ($self,$args) {
        my %metaInfo;
        my $db = $self->db;
        my $gotIv;
        my %data;
        $data{part_evnt} = $self->evntId;
        my $formCfg = $self->formCfg;
        $self->log->debug(dumper $formCfg);
        for my $entry (@{$formCfg}) {
            next if $entry->{key} !~ /^part_/;
            next if $entry->{set}{readOnly};
            next if ($entry->{set}{visibility} // '') eq 'excluded';
            $data{$entry->{key}} = $args->{$entry->{key}};
        }
        $data{part_id} = $args->{part_id} if $args->{part_id};
        $self->log->debug('action data: '.dumper(\%data));
        if ($type eq 'enroll' or $type eq 'add') {
            $data{part_create_ts} = time;
            $data{part_evnt} = $self->evntId;
            if ($type eq 'add') {
                $data{part_enroller} = $self->user->partId;
            }
            if ($type eq 'enroll') {
                $data{part_email} = lc(delete $args->{email});
                $data{part_email_validated_ts} = time;
                $data{part_hash} = scrypt_hash($args->{pass1});  
            }
            $data{part_id} = $metaInfo{recId} =
                $db->insert('part',\%data)->last_insert_id;
        }
        else {
            die mkerror(5739,trm("No, you may not edit this user!"))
                unless $self->user->mayIEditPart($args->{part_id});
            my $part = $db->select('part','*',{
                part_id => $data{part_id}
            })->hash;

            if ($gotIv = $part->{part_invo}){
                delete $data{part_shirt};
                delete $data{part_shirt_address};
            }
            # sqlite is particular in this way
            $data{part_distance_km} = undef
                unless $data{part_distance_km};
            my $tx = $db->begin;
            $self->log->debug(dumper \%data);
            $db->update('part', \%data,{
                part_id => $data{part_id},
                part_evnt => $self->evntId,
            });
            die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
            $self->resetSposorConfirmation($data{part_id})
                if $part->{part_transport} 
                    and $part->{part_transport} != $data{part_transport};
            $tx->commit;
        }

        $self->confirmMail($data{part_id});

        return $type eq 'selfedit' ?
        {
            action => 'dataSaved',
            title => trm('Saved'),
            message => trm('Your changes have been saved.'),
            metaInfo => \%metaInfo
        } :
        {
            action => 'dataSaved',
            metaInfo => \%metaInfo
        };
    };

    return [
        $type eq 'selfedit' ? (
        {
            label => trm('Edit Sponsor List'),
            action => 'popup',
            key => 'sponsor',
            name => 'SponsorList',
            popupTitle => trm('Sponsor Table'),
            cancelLable => trm('Close'),
            set => {
                height => 600,
                width => 1200
            },
            backend => {
                plugin => 'Sponsor',
                config => {
                    mode => 'part'
                }
            }
        }):(),
        ($type eq 'pwreset' or $type eq 'enroll') ? ({
            label => trm('Request Token'),
            action => 'submit',
            key => 'sendToken',
            actionHandler => sub ($self,$args) {
                $self->mailer->sendMail({
                    to => lc($args->{email}),
                    template => $self->controller->lngTmpl('tokenmail',ext=>'email'),
                    args => {
                        token => $self->getToken(lc($args->{email})),
                        email => lc($args->{email}),
                        app => $type eq 'pwreset' ? 'passwortreset' : 'registration',
                        url => $self->app->config->cfgHash->{BACKEND}{base_url}
                    }
                });
                return {
                    action => 'showMessage',
                    title => trm('Token sent'),
                    message => trm('The token has been sent to your Mailbox.'),
                };
            }
        }) : (),
        $type eq 'pwreset' ? ({
            label => trm('Set Password'),
            action => 'submit',
            key => 'setPassword',
            actionHandler => sub ($self,$args) { 
                for (qw(email token pass1 pass2)){
                    die mkerror(3893,trm('%1 is required',$_))
                        unless $args->{$_};
                }
                eval {
                    my $db = $self->db;
                    $db->update('part',{
                        part_hash => scrypt_hash($args->{pass1})
                    },{
                        part_email => lc($args->{email}),
                        part_evnt => $self->evntId,
                    });
                    die mkerror(3834,trm("Failed to update record"))
                            unless $db->query('SELECT changes() AS c')
                                ->hash->{c} == 1;
                };
                if ($@) {
                    $self->log->error($@);
                    die mkerror(3884,
                        trm("Failed to update password for %1",lc($args->{email})));
                }
                return {
                    action => 'dataSaved'
                };
            }
        }
        ):(
            {
            label => $type =~ /edit$/
               ? trm('Save Changes')
               : trm('Enroll Participant'),
            action => 'submit',
            key => 'save',
            actionHandler => $handler
        },
        )
    ];
};

sub getAllFieldValues ($self,$args,$currentForm,$options) {
    return {} if $self->config->{type} !~ /edit$/;
    my $id = $args->{selection}{part_id} // $self->user->partId;
    return {} unless $id;
    return {} unless $self->user->mayIEditPart($id);
    my $db = $self->db;
    my $data = $db->query(<<'SQL_END',$id,$self->evntId)->hash;
SELECT
    part_id,
    part_given,
    part_family,
    part_sex,
    part_yearofbirth,
    part_relay,
    part_publish,
    part_mailinglist,
    part_transport,
    shirt_name,
    tracktok_tag as part_tracktok,
    token_distance,
    part_distance_km,
    part_grop,
    part_shirt,
    part_shirt_address
FROM part
LEFT JOIN tracktok ON part.part_tracktok = tracktok_id
LEFT JOIN (
    SELECT track_tracktok,track_evnt,
      printf('%.1f km',MAX(track_distance_m)/1000.0) AS token_distance
    FROM track
    GROUP BY track_tracktok,track_evnt
) x ON x.track_tracktok = part.part_tracktok AND part_evnt = x.track_evnt
LEFT JOIN shirt ON part_shirt = shirt_id
WHERE part_id = ? AND part_evnt = ?
SQL_END
    $data->{part_cancellation_ts} = localtime($data->{part_cancellation_ts})
        ->strftime("%d.%m.%Y")
        if $data->{part_cancellation_ts};
    $data->{spon_link} = $self->app->config->cfgHash->{BACKEND}{base_url}
        . '/'.$data->{part_id} if $data->{part_id};
    return $data;
}

sub mailer ($self) {
    my $evnt = $self->db->select('evnt',undef,{evnt_id => $self->evntId})->hash;
    O2hSrv::Model::Email->new( evnt=>$evnt,app=> $self->app, log=>$self->log );
}

sub confirmMail ($self,$partId) {
    my $db = $self->db;
    my $rec = $db->query(<<'SQL_END',$partId)->hash;
SELECT
    pe.part_given AS enroller_given,
    pe.part_family AS enroller_family,
    pe.part_email AS enroller_email,
    invo_create_ts,
    shirt_name,
    shirt_price,
    pp.part_id,
    pp.part_shirt_address,
    pp.part_given,
    pp.part_family,
    pp.part_yearofbirth,
    sex_name,
    pp.part_email,
    evnt_name,
    transport_name,
    pp.part_relay,
    pp.part_mailinglist,
    pp.part_publish,
    grop_name,
    pp.part_create_ts,
    tracktok_tag
FROM part AS pp
JOIN evnt ON pp.part_evnt = evnt_id
JOIN sex ON pp.part_sex = sex_id
LEFT JOIN invo ON pp.part_invo = invo_id
LEFT JOIN grop ON pp.part_grop = grop_id
LEFT JOIN shirt ON pp.part_shirt = shirt_id
LEFT JOIN transport ON pp.part_transport = transport_id
LEFT JOIN part AS pe ON pp.part_enroller = pe.part_id
LEFT JOIN tracktok ON pp.part_tracktok = tracktok_id
WHERE pp.part_id = ?
SQL_END
    for my $key (keys %$rec) {
        next unless $key =~ /_ts$/;
        $rec->{$key} = localtime($rec->{$key})
            ->strftime("%d.%m.%Y %H:%M") if $rec->{$key};
    }
    my @attachements;
    if ($rec->{shirt_price} and not $rec->{invo_create_ts}){
        my $iv = O2hSrv::Model::InvoiceShirt->new(
          app => $self->app,
          log => $self->log,
          partId => $partId,
          template => $self->controller->lngTmpl(
              'invoice-shirt',
              ext => 'tex',
            )
        );
        push @attachements, {
            attributes => {
                name => localtime->strftime(
                    'tshirt-'.$partId.'-%Y-%m-%d-%H-%M-%S.pdf'),
                content_type => "application/pdf",
                encoding => 'base64'
            },
            body => $iv->getPdf
        };
    }
    $rec->{spon_link} =
        $self->app->config->cfgHash->{BACKEND}{base_url}
        . '/'.$rec->{part_id};
    $self->mailer->sendMail({
        to => $rec->{enroller_email}
            // $rec->{part_email},
        template => $self->controller->lngTmpl('part',ext=>'email'),
        args => $rec,
        attachements => \@attachements,
    });
}

sub resetSposorConfirmation ($self,$partId) {
    my $spons = $self->db->select('spon','*',{
        spon_part => $partId,
        spon_pkm => { '>' => 0},
        spon_confirmed_ts =>  { '>' => 0}
    })->hashes->each(sub ($rec)  {
        $self->sponForm->sendVerificationMail($rec->{spon_id})
    });
}

sub getToken ($self,$inemail,$slot=sprintf("%04x",int(time / (8*3600)))) {
    my $email = lc($inemail//'');
    $email =~ s/^\s*(\S+)\s*$/$1/;
    return "no-token" unless $email;
    my $token = $slot.'g'.substr(md5_sum($email.$self->app->secrets->[0].$slot),0,4);
    $self->log->debug("Calculated $email -> $token");
    return $token;
}

sub checkToken ($self,$email,$token) {
    return 0 unless $email and $token;
    $self->log->debug("Checking $email<>$token");
    my ($slot,$sum) = split /g/,$token,2;
    return 0 if time - hex($slot)*3600*8 > 2*3600*8;
    return lc($token) eq lc($self->getToken($email,$slot));
}
1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
