package O2hSrv::GuiPlugin::Evnt;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Time::Piece;
=head1 NAME

O2hSrv::GuiPlugin::Evnt - Evnt Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Evnt;

=head1 DESCRIPTION

The Event Gui.

=cut

has checkAccess => sub ($self) {
    return 0 if $self->user->userId eq '__ROOT';
    return $self->user->may('admin');
};


=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractTable> plus:

=cut

=head2 tableCfg


=cut

has tableCfg => sub ($self) {
    return [
        {
            label => trm('Id'),
            type => 'number',
            width => '1*',
            key => 'evnt_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '6*',
            key => 'evnt_name',
            sortable => true,
        },
        {
            label => trm('Tag'),
            type => 'string',
            width => '1*',
            key => 'evnt_tag',
            sortable => true,
        },
        {
            label => trm('URL'),
            type => 'string',
            width => '6*',
            key => 'evnt_url',
            sortable => true,
        },
        {
            label => trm('Duration'),
            type => 'string',
            width => '6*',
            key => 'evnt_duration',
            sortable => true,
        },
        {
            label => trm('Official Start'),
            type => 'string',
            width => '6*',
            key => 'evnt_start_official',
            sortable => true,
        },
        {
            label => trm('First Start'),
            type => 'string',
            width => '6*',
            key => 'evnt_start_first',
            sortable => true,
        },
        {
            label => trm('Last Start'),
            type => 'string',
            width => '6*',
            key => 'evnt_start_last',
            sortable => true,
        },
        {
            label => trm('Kids Year'),
            type => 'string',
            width => '6*',
            key => 'evnt_kid_year',
            sortable => true,
        },
        {
            label => trm('Local Project Percentage'),
            type => 'string',
            width => '6*',
            key => 'evnt_localproject_percentage',
            sortable => true,
        },
        {
            label => trm('Group Percentage'),
            type => 'string',
            width => '6*',
            key => 'evnt_grop_percentage',
            sortable => true,
        },
        {
            label => trm('ShirtAddr'),
            type => 'string',
            width => '2*',
            key => 'evnt_shirtaddr',
            sortable => true,
        },
        {
            label => trm('Lap Length'),
            type => 'string',
            width => '6*',
            key => 'evnt_lap_km',
            sortable => true,
        },
        {
            label => trm('Fee Age'),
            type => 'string',
            width => '2*',
            key => 'evnt_fee',
            sortable => true,
        },
        {
            label => trm('Fee Age'),
            type => 'string',
            width => '2*',
            key => 'evnt_fee_age',
            sortable => true,
        },

     ]
};

=head2 actionCfg

Only users who can write get any actions presented.

=cut

has actionCfg => sub {
    my $self = shift;
    return [] if $self->user and not $self->user->may('admin');

    return [
        {
            label => trm('Add Event'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddEvntForm',
            key => 'add',
            popupTitle => trm('New Event'),
            set => {
                height => 800,
                width => 500
            },
            backend => {
                plugin => 'EvntForm',
                config => {
                    type => 'add'
                }
            }
        },
        {
            label => trm('Edit Event'),
            action => 'popup',
            key => 'edit',
            addToContextMenu => true,
            defaultAction => true,
            name => 'EditEvntForm',
            popupTitle => trm('Edit Event'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 800,
                width => 500
            },
            backend => {
                plugin => 'EvntForm',
                config => {
                    type => 'edit'
                }
            }
        },
        {
            label => trm('Delete Event'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Event. This will only work if there are no other entries referring to that Event.'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $id = $args->{selection}{evnt_id};
                die mkerror(4992,"You have to select a Event first")
                    if not $id;
                eval {
                    $self->db->delete('okt',{evnt_id => $id});
                };
                if ($@){
                    $self->log->error("remove okt $id: $@");
                    die mkerror(4993,"Failed to remove Event $id");
                }
                return {
                    action => 'reload',
                };
            }
        },
        {
            label => trm('Edit Shirt Table'),
            action => 'popup',
            key => 'shirt',
            addToContextMenu => true,
            name => 'ShirtTable',
            popupTitle => trm('Shirt Table'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 600,
                width => 400
            },
            backend => {
                plugin => 'Shirt'
            }
        },
        {
            label => trm('Edit Transport Table'),
            action => 'popup',
            key => 'transport',
            addToContextMenu => true,
            name => 'TransportTable',
            popupTitle => trm('Transport Table'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 600,
                width => 400
            },
            backend => {
                plugin => 'Transport'
            }
        },
    ];
};

sub db {
    shift->user->mojoSqlDb;
};

sub getTableRowCount ($self,$args,$options) {
    return $self->db->select('evnt','COUNT(*) AS count')->hash->{count};
}

sub getTableData ($self,$args,$options) {
    my %SORT;
    my $db = $self->db;
    if ( $args->{sortColumn} ){
        %SORT = (
            ordery_by => { (
                $args->{sortDesc}
                ? '-desc'
                : '-asc' ), $args->{sortColumn}
            }
        );
    }

    my $data = $db->select('evnt',undef,undef,{
        %SORT,
        limit => $args->{lastRow}-$args->{firstRow}+1,
        offset => $args->{firstRow}
    })->hashes;
    for my $row (@$data) {
        $row->{_actionSet} = {
            edit => {
                enabled => true
            },
            delete => {
                enabled => true,
            },
            shirt => {
                enabled => true,
            },
            transport => {
                enabled => true,
            }
        };

        $row->{evnt_duration} =
            gmtime($row->{evnt_duration_s})
                ->strftime("%H:%M")
                    if $row->{evnt_duration_s};
        for my $field (qw(official first last)) {
            next unless $row->{"evnt_start_${field}_ts"};
            $row->{"evnt_start_${field}"} =
                localtime($row->{"evnt_start_${field}_ts"})
                    ->strftime("%d.%m.%Y %H:%M");
        }
    }
    return $data;
}

1;
__END__

=head1 COPYRIGHT

Copyright (c) 2020 by Tobias Oetiker. All rights reserved.

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-07-20 oetiker 0.0 first version

=cut
