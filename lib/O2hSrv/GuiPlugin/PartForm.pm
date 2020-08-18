package O2hSrv::GuiPlugin::PartForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;

=head1 NAME

OktDB::GuiPlugin::PartForm - Room Edit Form

=head1 SYNOPSIS

 use OktDB::GuiPlugin::PartForm;

=head1 DESCRIPTION

The Location Edit Form

=cut

has checkAccess => sub ($self) {
    return 1 if $self->user->partId;
    return 0;
};

has evntId => sub ($self) {
    $self->app->config->cfgHash->{BACKEND}{evnt_id};
};

=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractForm> plus:

=cut

sub db ($self) {
    $self->user->mojoSqlDb;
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
    my %req;
    my $type = $self->config->{type} // 'unknown';
    my $mode = $self->config->{mode};

    if ($type ne 'new'){
        $req{required} = true;
    }
    return [
        $self->config->{type} =~ /^edit/ ? ( {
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
                %req,
            },
        },
        {
            key => 'part_family',
            label => trm('Family Name'),
            widget => 'text',
            set => {
                %req,
            },
        },
        {
            key => 'part_sex',
            label => trm('Sex'),
            widget => 'selectBox',
            set => {
                %req,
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
            }
        },
        {
            key => 'part_yearofbirth',
            label => trm('Year of Birth'),
            widget => 'text',
            set => {
                %req,
            },
            validator => sub ($value,$fieldName,$form) {
                return trm('expected year')
                    unless $value =~ /^[12]\d{3}$/;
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
        {
            key => 'part_relay',
            label => trm('Relay'),
            widget => 'checkBox',
            set => {
                label => trm('Runnig as part of Relay with others.')
            }
        },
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
            set => {
                liveUpdateOnRxMatch => '^\S{4}-\S{4}$',
                placeholder => trm('Start the TrackTok App on your Mobile to find your Tag.')
            },
            validator => sub ($value,$fieldName,$form) {
                my $tti = ($self->db->select('tracktok','tracktok_id',{
                        tracktok_tag => uc($value) })->hash // {})->{tracktok_id};
                return trm('Unbekannter Tag') unless $tti;
                $_[0] = $tti;
                return "";
            },
        },
          $self->config->{type} =~ /^edit/ ? ( {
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
            {
                key => 'part_shirt',
                label => trm('Shirt Size'),
                widget => 'selectBox',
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
        $args->{part_evnt} = $self->app->evntId;
        my $fieldMap = { (map { 
                "part_".$_ => $args->{"part_".$_} 
            } qw(given evnt family sex tracktok yearofbirth grop relay publish
            shirt shirt_address)),
            part_enroller => $self->user->partId,
            $mode eq 'self' ? (
                part_mailinglist => $args->{part_mailinglist}
            ): ()
        };
        if ($type eq 'add')  {
            $fieldMap->{part_create_ts} = time;
            $metaInfo{recId} = $self->db->insert('part',$fieldMap)->last_insert_id;
        }
        else {
            die mkerror(5739,trm("No, you may not edit this user!"))
                unless $self->user->mayIEditPart($args->{part_id});
            delete $fieldMap->{part_enroller};
            my $db = $self->db;
            $db->update('part', $fieldMap,{ 
                part_id => $args->{part_id},
                part_evnt => $self->app->evntId,
            });
            die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
        }
        return $mode eq 'self' ?
        { 
            action => 'showMessage',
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
        $mode eq 'self' ? {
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
        } : (),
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
    return {} unless $self->user->mayIEditPart($id);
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
    tracktok_tag as part_tracktok,
    part_grop,
    part_shirt,
    part_shirt_address
FROM part
LEFT JOIN tracktok ON part_tracktok = tracktok_id
WHERE part_id = ? AND part_evnt = ?
SQL_END
    $data->{part_cancellation_ts} = localtime
        ->strptime($data->{part_cancellation_ts},"%s")
        ->strftime("%d.%m.%Y") 
        if $data->{part_cancellation_ts};
    $data->{spon_link} = $self->app->config->cfgHash->{BACKEND}{base_url}
        . '/REST/v1/go/'.$data->{part_id};
    return $data;
}


1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
