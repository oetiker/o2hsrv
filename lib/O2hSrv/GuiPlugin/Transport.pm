package O2hSrv::GuiPlugin::Transport;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
=head1 NAME

O2hSrv::GuiPlugin::Transport - Transport Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Transport;

=head1 DESCRIPTION

The Table Gui.

=cut

has checkAccess => sub {
    my $self = shift;
    return 0 if $self->user->userId eq '__ROOT';
    return $self->user->may('admin');
};
  
=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractTable> plus:

=cut

has formCfg => sub ($self) {
    return [
        {
            key => 'evnt_id',
            widget => 'hiddenText',
        },
    ]
};


=head2 tableCfg


=cut

has tableCfg => sub {
    my $self = shift;
    return [
        {
            label => trm('Id'),
            type => 'number',
            width => '1*',
            key => 'transport_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '6*',
            key => 'transport_name',
            sortable => true,
        },
        {
            label => trm('Order'),
            type => 'number',
            width => '1*',
            key => 'transport_order',
            sortable => true,
        },
        {
            label => trm('Description'),
            type => 'string',
            width => '6*',
            key => 'transport_desc',
            sortable => true,
        },
        {
            label => trm('Stempelkarte'),
            type => 'checkBox',
            width => '6*',
            key => 'transport_scard',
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
            label => trm('Add'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddTransportForm',
            key => 'add',
            popupTitle => trm('New Transport'),
            set => {
                height => 200,
                width => 400
            },
            backend => {
                plugin => 'TransportForm',
                config => {
                    type => 'add'
                }
            }
        },
        {
            label => trm('Edit'),
            action => 'popup',
            key => 'edit',
            addToContextMenu => false,
            name => 'EditTransportForm',
            popupTitle => trm('Edit Transport'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 200,
                width => 400
            },
            backend => {
                plugin => 'TransportForm',
                config => {
                    type => 'edit',
                }
            }
        },
        {
            label => trm('Remove'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Transport? This will only work if there are no other entries referring to that Transport.'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $id = $args->{selection}{transport_id};
                die mkerror(4992,"You have to select a transport member first")
                    if not $id;
                eval {
                    $self->db->delete('transport',{transport_id => $id});
                };
                if ($@){
                    $self->log->error("remove transport $id: $@");
                    die mkerror(4993,"Failed to remove transport $id");
                }
                return {
                    action => 'reload',
                };
            }
        }
    ];
};

sub db {
    shift->user->mojoSqlDb;
};

sub getAllFieldValues ($self,$args,$current,$options) {
    return {
        evnt_id => $args->{selection}{evnt_id}
    };
}

sub getTableRowCount ($self,$args,$options) {
    my $evntId =
        $args->{formData}{evnt_id}
        // $args->{parentFormData}{selection}{evnt_id};
    #$self->log->debug(dumper $args);
    return $self->db->select('transport','COUNT(*) AS count',{
        transport_evnt => $evntId
    })->hash->{count};
}

sub getTableData ($self,$args,$options) {
    my $SORT = '';
    my $db = $self->db;
    my $order_by = $args->{sortColumn}
        ? {($args->{sortDesc} ? '-desc' : '-asc') => $args->{sortColumn}}
        : {-asc => ['transport_name']};
    my %range = $args->{lastRow}
        ? (limit => ($args->{lastRow}-$args->{firstRow}+1), offset => $args->{firstRow})
        : ();

    my $evntId = 
        $args->{formData}{evnt_id}
        // $args->{parentFormData}{selection}{evnt_id};
    my $data = $self->db->select('transport','*',{
        transport_evnt => $evntId
    },{%range, order_by => $order_by
    })->hashes;
    for my $row (@$data) {
        $row->{_actionSet} = {
            edit => {
                enabled => true
            },
            delete => {
                enabled => true,
            },
        };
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
