package O2hSrv::GuiPlugin::Group;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
=head1 NAME

O2hSrv::GuiPlugin::Group - Group Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Group;

=head1 DESCRIPTION

The Table Gui.

=cut

has checkAccess => sub ($self) {
    return 0 if $self->user->userId eq '__ROOT';
    return 1 if $self->user->may('admin');
    return 0;
};
  
=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractTable> plus:

=cut

has formCfg => sub ($self) {
    return [
        {
            key => 'part_id',
            widget => 'hiddenText',
        },
    ]
};


=head2 tableCfg


=cut

has tableCfg => sub {
    my $self = shift;
    my $grop_pct = $self->db->select('evnt','evnt_grop_percentage',{
        evnt_id => $self->app->evntId
    })->hash->{evnt_grop_percentage};

    return [
        {
            label => trm('Id'),
            type => 'number',
            width => '1*',
            key => 'grop_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '4*',
            key => 'grop_name',
            sortable => true,
        },
        {
            label => trm('Boss'),
            type => 'string',
            width => '4*',
            key => 'pers_email',
            sortable => true,
        },
        {
            label => trm('Public'),
            type => 'string',
            width => '3*',
            key => 'grop_public',
            sortable => true,
        },
        $grop_pct > 0 ? ({
            label => trm('Money'),
            type => 'string',
            width => '3*',
            key => 'grop_money',
            sortable => true,
        },
        {
            label => trm('Cause'),
            type => 'string',
            width => '4*',
            key => 'grop_cause',
            sortable => true,
        },
        {
            label => trm('Bank IBAN'),
            type => 'string',
            width => '4*',
            key => 'grop_act_iban',
            sortable => true,
        },
        {
            label => trm('Bank Desc'),
            type => 'string',
            width => '6*',
            key => 'grop_act_desc',
            sortable => true,
        }):(),
     ]
};


=head2 actionCfg

Only users who can write get any actions presented.

=cut

has actionCfg => sub {
    my $self = shift;
    return [
        {
            label => trm('Add'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddGroupForm',
            key => 'add',
            popupTitle => trm('New Group'),
            set => {
                height => 500,
                width => 400
            },
            backend => {
                plugin => 'GroupForm',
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
            name => 'EditGroupForm',
            popupTitle => trm('Edit Group'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 500,
                width => 400
            },
            backend => {
                plugin => 'GroupForm',
                config => {
                    type => 'edit',
                }
            }
        },
        {
            label => trm('Remove Group'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Group?'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $id = $args->{selection}{grop_id};
                die mkerror(4992,"You have to select a group first")
                    if not $id;
                eval {
                    $self->db->delete('group',{
                        grop_evnt => $self->app->evntId,
                        grop_id => $id});
                };
                if ($@){
                    $self->log->error("remove group $id: $@");
                    die mkerror(4993,"Failed to remove group $id");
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

sub getTableRowCount ($self,$args,$options) {
    return $self->db->select('grop','COUNT(*) AS grop', {
        grop_evnt => $self->app->evntId,
    })->hash->{count};
}

sub getTableData ($self,$args,$options) {
    my $SORT = '';
    my $db = $self->db;
    my $dbh = $db->dbh;

    if ( $args->{sortColumn} ){
        $SORT = 'ORDER BY '.$dbh->quote_identifier($args->{sortColumn}).(
            $args->{sortDesc} 
            ? ' DESC' 
            : ' ASC' 
        );
    }
    my $data = $db->query(<<"SQL_END",$self->app->evntId,
    SELECT * FROM (
        SELECT 
            *,pers_email
        FROM
            grop
        JOIN pers ON grop_pers = pers_id 
        WHERE
            grop_evnt = ?
    )
    $SORT
    LIMIT ? OFFSET ?
SQL_END
       $args->{lastRow}-$args->{firstRow}+1,
       $args->{firstRow},
    )->hashes;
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
