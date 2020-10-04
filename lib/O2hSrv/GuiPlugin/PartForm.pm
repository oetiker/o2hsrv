package O2hSrv::GuiPlugin::PartForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
use O2hSrv::Model::InvoiceShirt;
use O2hSrv::Model::Email;

=head1 NAME

OktDB::GuiPlugin::PartForm - Room Edit Form

=head1 SYNOPSIS

 use OktDB::GuiPlugin::PartForm;

=head1 DESCRIPTION

The Location Edit Form

=cut

has checkAccess => sub ($self) {
    return 1 if $self->user->partId or $self->user->may('admin');
    return 0;
};

has evntId => sub ($self) {
    $self->app->config->cfgHash->{BACKEND}{evnt_id};
};

has iv => sub ($self) {
};

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

sub db ($self) {
    $self->app->database->sql->db;
}


# has screenOpts => sub {
#     my $self = shift;
#     my $opts = $self->SUPER::screenOpts;
#     if ($self->config->{mode} eq 'self') {
#         return {
#             %$opts,
#             # an alternate layout for this screen
#             layout => {
#                  class => 'qx.ui.layout.Dock',
#                  set => {},
#             },
#             # # and settings accordingly
#             container => {
#                 set => {
#                     maxWidth => 700,
#                     width => 700,
#                     maxHeight => 850,
#                     height => 850,
#                     allowShrinkX => true,
#                     allowShrinkY => true,
#                     allowGrowX => true,
#                     allowGrowY => true,
#                     alignX => 'left',
#                     alignY => 'top',
#                 },
#                 addProps => {
#                     edge => 'north'
#                 }
#             }
#         }
#     }
#     return $opts;
# };

=head2 formCfg

Returns a Configuration Structure for the Location Entry Form.

=cut



has formCfg => sub ($self) {
    my $db = $self->db;
    my $type = $self->config->{type} // 'unknown';
    my $mode = $self->config->{mode};
    my $id = $self->args && $self->args->{selection}{part_id}
     // $self->user->partId;
    my $gotIv = $type =~ /^edit/ ? ($db->select('part','part_invo',{
        part_id => $id
    })->hash // {})->{part_invo} : undef;
    my $evntStarted = $db->select('evnt',undef,{
        evnt_id => $self->app->evntId
    })->hash->{evnt_start_first_ts} < time;
    $self->log->debug("#### gotIf $type $gotIv") if $gotIv;
    my $shirts = $db->select(
        'shirt',[\"shirt_id AS key",\"shirt_name || ' - ' || shirt_price || ' CHF' AS title"],{
            shirt_evnt => $self->evntId,
        },[
            qw(shirt_id)
        ]
    )->hashes;
    my $groups = $db->select(
        'grop',[\"grop_id AS key",\"grop_name AS title"],{
            grop_evnt => $self->evntId,
            -or => {
                grop_private => false,
                grop_boss => $self->user->partId,
            }
        },[
            qw(grop_name)
        ]
    )->hashes;
    return [
        $type =~ /^edit/ ? ( {
            key => 'part_id',
            label => trm('PartId'),
            widget => 'text',
            set => {
                required => true,
                readOnly => true,
                nativeContextMenu => true,
            },
        }) : (),

        {
            key => 'part_given',
            label => trm('Given Name'),
            widget => 'text',
            set => {
                required => true,
            },
        },
        {
            key => 'part_family',
            label => trm('Family Name'),
            widget => 'text',
            set => {
                required => true,
            },
        },
        {
            key => 'part_sex',
            label => trm('Sex'),
            widget => 'selectBox',
            set => {
                required => true,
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
            set => {
                required => true,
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
            cfg => {
                structure => [
                    {
                        key => undef, title => trm('Not part of a group')
                    }, @{$groups->to_array}
                ]
            }
        } ) : (),
        # {
        #     key => 'part_relay',
        #     label => trm('Relay'),
        #     widget => 'checkBox',
        #     set => {
        #         label => trm('Runnig as part of Relay with others.')
        #     }
        # },
        $mode eq 'self' ?
        {
            key => 'part_mailinglist',
            label => trm('Mailinglist'),
            widget => 'checkBox',
            set => {
                label => trm('Keep me informed about future events.')
            }
        } : (),
        {
            key => 'part_publish',
            label => trm('Public'),
            widget => 'checkBox',
            set => {
                label => trm('Please publish my results.')
            },
        },
        {
            key => 'part_tracktok',
            label => trm('TrackTok Tag'),
            widget => 'text',
            triggerFormReset => true,
            set => {
                liveUpdateOnRxMatch => '^\S{4}-\S{4}$',
                placeholder => trm('Start the TrackTok App on your Mobile to find your Tag.')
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
                key => 'distance_header'
        },
        {
            key => 'token_distance',
            label => trm('TrackTok Distance'),
            widget => 'text',
            set => {
                readOnly => true,
            },
        },
        {
            key => 'part_distance_km',
            label => trm('Selfreported Distance (km)'),
            widget => 'text',
            set => {
                placeholder => trm('x.y    (in Kilometer)')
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
        $type =~ /^edit/ ? ( {
                widget => 'header',
                label => trm('Sponsor-Link'),
                note => trm('Ask your firends to go to the following link, to commit to sponsoring you. Click to copy!'),
                key => 'sponsor_link'
            },
            {
            key => 'spon_link',
            label => trm('SponsorLink'),
            widget => 'text',
            copyOnTap => true,

            set => {
                required => false,
                readOnly => true,
                nativeContextMenu => true,
            },
        },
        ) : (),
        $shirts->size ? (
            {
                widget => 'header',
                label => trm('Lauf T-Shirt Order'),
                note => trm('If you would like to order a tshirt to commemorate your participation in this event. Please fill in the information below. Upon request we will also mail the shirt to your for 10 Franks extra. If you would like this please fill in your address. Otherwise we will inform you when the tshirt is ready for pickup at Cafe Grogg in Olten.'),
                key => 'shirttitle'
            },

            $type ne 'new' ? ({
                key => 'shirt_name',
                label => trm('Shirt Size'),
                widget => 'text',
                set => {
                    readOnly => true,
                    visibility => $gotIv ? 'visible' : 'excluded',
                },
            }):(),
            {
                key => 'part_shirt',
                label => trm('Shirt Size'),
                widget => 'selectBox',
                set => {
                    visibility => $gotIv ? 'excluded' : 'visible',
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
            },
            {
                key => 'part_shirt_address',
                label => trm('Shirt Shipping Address'),
                widget => 'textArea',
                set => {
                    readOnly => $gotIv ? true : false,
                    placeholder => "Maria Muster\nBeispielstrass 42\n3432 Example"
                }
            } ) : (),
    ];
};

has actionCfg => sub {
    my $self = shift;
    my $type = $self->config->{type} // 'add';
    my $mode = $self->config->{mode};

    my $handler = sub {
        my $self = shift;
        my $args = shift;
        my %metaInfo;
        my $db = $self->db;
        my $gotIv;
        $args->{part_evnt} = $self->app->evntId;
        my $fieldMap = { (map {
                exists $args->{"part_".$_} ? ("part_".$_ => $args->{"part_".$_} ):()
            } qw(given evnt family sex relay distance_km
                tracktok yearofbirth grop publish
                shirt shirt_address)),
            # relay removed
            part_enroller => $self->user->partId,
            $mode eq 'self' ? (
                part_mailinglist => $args->{part_mailinglist}
            ): ()
        };

        if ($type eq 'add')  {
            $fieldMap->{part_create_ts} = time;
            $args->{part_id} = $metaInfo{recId} =
                $db->insert('part',$fieldMap)->last_insert_id;
        }
        else {
            die mkerror(5739,trm("No, you may not edit this user!"))
                unless $self->user->mayIEditPart($args->{part_id});
            delete $fieldMap->{part_enroller};

            if ($gotIv = $db->select('part','part_invo',{
                part_id => $args->{part_id}
            })->hash->{part_invo}){
                delete $fieldMap->{part_shirt};
                delete $fieldMap->{part_shirt_address};
            }
            # sqlite is particular in this way
            $fieldMap->{part_distance_km} = undef
                unless $fieldMap->{part_distance_km};
            $db->update('part', $fieldMap,{
                part_id => $args->{part_id},
                part_evnt => $self->app->evntId,
            });
            die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
        }

        $self->confirmMail($args->{part_id});

        return $mode eq 'self' ?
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
        $mode eq 'self' ? (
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
        },
        # {
        #     label => trm('Invoice'),
        #     action => 'download',
        #     key => 'invoice',
        #     actionHandler => sub ($self,$args) {
        #         my $partId = $args->{part_id};
        #         die mkerror(5739,trm("No, you may not access this user!"))
        #             unless $self->user->mayIEditPart($partId);
        #         my $iv = O2hSrv::Model::InvoiceShirt->new(
        #             app => $self->app,
        #             log => $self->log,
        #             partId => $partId,
        #         );
        #         my $asset = Mojo::Asset::Memory->new;
        #         $asset->add_chunk($iv->getPdf);
        #         return {
        #             asset => $asset,
        #             type => 'application/pdf',
        #             filename => localtime->strftime(    ('tshirt-invoice-%Y-%m-%d-%H-%M-%S.pdf')
        #             )
        #         }
        #     },

        #     backend => {
        #         plugin => 'Sponsor',
        #         config => {
        #             mode => 'part'
        #         }
        #     }
        # }
        ) : (),
        {
            label => $type =~ /^edit/
               ? trm('Save Changes')
               : trm('Enroll Participant'),
            action => 'submit',
            key => 'save',
            actionHandler => $handler
        },
    ];
};

has grammar => sub {
    my $self = shift;
    $self->mergeGrammar(
        $self->SUPER::grammar,
        {
            _vars => [ qw(type mode) ],
            type => {
                _doc => 'type of form to show: edit, add, new',
                _re => '(edit|add|new)'
            },
            mode => {
                _doc => 'self or enroller mode',
                _re => '(self|enroller)'
            },
        },
    );
};

sub getAllFieldValues ($self,$args,$currentForm,$options) {
    return {} if $self->config->{type} !~ /^edit/;
    my $id = $args->{selection}{part_id} // $self->user->partId;
    return {} unless $id;
    return {} unless $self->user->may('admin') or $self->user->mayIEditPart($id);
    my $db = $self->db;
    my $data = $db->query(<<SQL_END,$id,$self->app->evntId)->hash;
SELECT
    part_id,
    part_given,
    part_family,
    part_sex,
    part_yearofbirth,
    part_relay,
    part_publish,
    part_mailinglist,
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
    O2hSrv::Model::Email->new( app=> $self->app, log=>$self->log );
}

sub confirmMail ($self,$partId) {
    my $db = $self->db;
    my $rec = $db->query(<<SQL_END,$partId)->hash;
SELECT
    pe.part_given AS enroller_given,
    pe.part_family AS enroller_family,
    pe.part_email AS enroller_email,
    invo_create_ts,
    shirt_name,
    pp.part_id,
    pp.part_shirt_address,
    pp.part_given,
    pp.part_family,
    pp.part_yearofbirth,
    sex_name,
    pp.part_email,
    evnt_name,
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
    if ($rec->{shirt_name} and not $rec->{invo_create_ts}){
        my $iv = O2hSrv::Model::InvoiceShirt->new(
          app => $self->app,
          log => $self->log,
          partId => $partId,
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
    $self->log->debug(dumper $rec);
    $self->mailer->sendMail({
        to => $rec->{enroller_email}
            // $rec->{part_email},
        template => $self->controller->lngTmpl('part',ext=>'email'),
        args => $rec,
        attachements => \@attachements,
    });
}

1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
