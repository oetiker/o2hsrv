package O2hSrv::GuiPlugin::EvntForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Time::Piece;


=head1 NAME

O2hSrv::GuiPlugin::EvntForm - Room Edit Form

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
    my %startDefaults = (
        widget => 'text',
        set => {
            placeholder => trm('dd.mm.yyyy hh:mm'),
            required => true,
        },
        validator => sub ($value,$fieldName,$form) {
            my $t = eval {
                localtime->strptime($value,"%d.%m.%Y %H:%M")->epoch;
            };
            if ($@) {
                return trm('Invalid date');
            }
            $_[0] = $t;
            return "";
        }
    );

    return [
        $self->config->{type} eq 'edit' ? {
            key => 'evnt_id',
            label => trm('Id'),
            widget => 'hiddenText',
            set => {
                readOnly => true,
            },
        } : (),

        {
            key => 'evnt_name',
            label => trm('Name'),
            widget => 'text',
            set => {
                required => true,
            },
        },
        {
            key => 'evnt_tag',
            label => trm('Tag'),
            widget => 'text',
            set => {
                required => true,
            },
        },
         {
            key => 'evnt_langs',
            label => trm('Languages'),
            widget => 'text',
            set => {
                required => true,
                placeholder => 'de,tr',
            },
        },
        {
            key => 'evnt_url',
            label => trm('URL'),
            widget => 'text',
            set => {
                required => true,
            },
        },
        {
            key => 'evnt_duration_s',
            label => trm('Duration'),
            widget => 'text',
            set => {
                required => true,
                placeholder => trm('hh:mm')
            },
            validator => sub ($value,$fieldName,$form) {
                my $t = eval {
                    gmtime->strptime($value,"%H:%M")->epoch;
                };
                if ($@) {
                    return trm('Invalid date');
                }
                $_[0] = $t;
                return "";
            },
        },
        {
            key => 'evnt_start_official_ts',
            label => trm('Official Start'),
            %startDefaults
        },
        {
            key => 'evnt_start_first_ts',
            label => trm('First Start'),
            %startDefaults
        },
        {
            key => 'evnt_start_last_ts',
            label => trm('Last Start'),
            %startDefaults
        },
        {
            key => 'evnt_kid_year',
            label => trm('Max Kid Birth Year'),
            widget => 'text',
            set => {
                required => true,
            },
            validator => sub ($value,$fieldName,$form) {
                $value =~ /^2\d{3}$/ or return trm("Expected a 4 digit Year");
                return "";
            },
        },
        {
            key => 'evnt_localproject_percentage',
            label => trm('Percentage for Local Project'),
            widget => 'text',
            set => {
                required => true,
            },
            validator => sub ($value,$fieldName,$form) {
                $value =~ /^\d+(?:\.\d+)?$/ or return trm("Expected a number");
                $value > 100 and return trm("Can't have over 100%");
                return "";
            },
        },
        {
            key => 'evnt_grop_percentage',
            label => trm('Group Percentage'),
            widget => 'text',
            set => {
                required => true,
            },
            validator => sub ($value,$fieldName,$form) {
                $value =~ /^\d+(?:\.\d+)?$/ or return trm("Expected a number");
                $value > 100 and return trm("Can't have over 100%");
                return "";
            },
        },
        {
            key => 'evnt_lap_km',
            label => trm('Lap Length (km)'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                $value =~ /^\d+(?:\.\d+)?$/ or return trm("Expected a number");
                return;
            },
        },
        {
            key => 'evnt_smtp',
            label => trm('SMTP Url'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                $value =~ m{^smtp://\S+$} or return trm("Expected an url");
                return "";
            },
        },
        {
            key => 'evnt_bcc',
            label => trm('BCC for Outgoing Mail'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                $value =~ m{^\S+\@\S+$} or return trm("Expected eMail Address");
                return "";
            },
        },
        {
            key => 'evnt_from',
            label => trm('From address for Outgoing Mail'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                $value =~ m{\S+\@\S+$} or return trm("Expected eMail Address");
                return "";
            },
        },
        {
            key => 'evnt_hide_token',
            label => trm('Hide Token Entry Field'),
            widget => 'checkBox',
        },
        {
            key => 'evnt_shirtaddr',
            label => trm('Require Address with Shirt Order'),
            widget => 'checkBox',
        },
        {
            key => 'evnt_shirt_postage',
            label => trm('Shirt Postage'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                return "Enter a Number" if $value !~ /^\d+(\.\d+)?$/;
                return;
            }
        },
        {
            key => 'evnt_fee',
            label => trm('Participation Fee'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                return "Enter a Number" if $value !~ /^\d+(\.\d+)?$/;
                return;
            }
        },
        {
            key => 'evnt_fee_age',
            label => trm('At which age to pay fee'),
            widget => 'text',
            validator => sub ($value,$fieldName,$form) {
                return "Enter an Age" if $value !~ /^\d{1,2}$/;
                return;
            }
        },
    ];
};

has actionCfg => sub ($self) {
    my $type = $self->config->{type} // 'add';

    my $handler = sub {
        my $self = shift;
        my $args = shift;
        my %metaInfo;
        my $fieldMap = { map {
            "evnt_".$_ => $args->{"evnt_".$_}
            } qw(name url duration_s start_official_ts start_first_ts tag langs
            start_last_ts kid_year localproject_percentage from bcc smtp
            grop_percentage shirtaddr lap_km hide_token fee fee_age shirt_postage)
        };
        if ($type eq 'add')  {
            $metaInfo{recId} = $self->db->insert('evnt',$fieldMap)->last_insert_id;
        }
        else {
            my $db = $self->db;
            $db->update('evnt', $fieldMap,{
                evnt_id => $args->{evnt_id},
            });
            die mkerror(3834,trm("Failed to update record"))
                unless $db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;
        }
        return {
            action => 'dataSaved',
            metaInfo => \%metaInfo
        };
    };

    return [
        {
            label => $type eq 'edit'
               ? trm('Save Changes')
               : trm('Add Event'),
            action => 'submit',
            key => 'save',
            actionHandler => $handler
        }
    ];
};

has grammar => sub ($self) {
    $self->mergeGrammar(
        $self->SUPER::grammar,
        {
            _vars => [ qw(type) ],
            type => {
                _doc => 'type of form to show: edit, add',
                _re => '(edit|add)'
            },
        },
    );
};

sub getAllFieldValues ($self,$args,$currentForm,$options) {
    return {} if $self->config->{type} ne 'edit';
    my $id = $args->{selection}{evnt_id};
    return {} unless $id;
    my $db = $self->db;
    my $data = $db->select('evnt',undef,
        {evnt_id => $id})->hash;

    $data->{evnt_duration_s} =
            gmtime($data->{evnt_duration_s})
                ->strftime("%H:%M")
                    if $data->{evnt_duration_s};
    for (qw(official first last)) {
        next unless $data->{"evnt_start_${_}_ts"};
        $data->{"evnt_start_${_}_ts"} =
            localtime($data->{"evnt_start_${_}_ts"})
                ->strftime("%d.%m.%Y %H:%M");
    }
    return $data;
}


1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
