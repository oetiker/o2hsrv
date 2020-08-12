package O2hSrv::GuiPlugin::Shirt;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
=head1 NAME

O2hSrv::GuiPlugin::Shirt - Shirt Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Shirt;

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
            key => 'shirt_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '6*',
            key => 'shirt_name',
            sortable => true,
        },
        {
            label => trm('Price'),
            type => 'number',
            width => '2*',
            key => 'shirt_price',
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
            label => trm('Add'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddShirtForm',
            key => 'add',
            popupTitle => trm('New Shirt'),
            set => {
                height => 200,
                width => 400
            },
            backend => {
                plugin => 'ShirtForm',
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
            name => 'EditShirtForm',
            popupTitle => trm('Edit Shirt'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 200,
                width => 400
            },
            backend => {
                plugin => 'ShirtForm',
                config => {
                    type => 'edit',
                }
            }
        },
        {
            label => trm('Remove'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Shirt? This will only work if there are no other entries referring to that Shirt.'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $id = $args->{selection}{shirt_id};
                die mkerror(4992,"You have to select a shirt member first")
                    if not $id;
                eval {
                    $self->db->delete('shirt',{shirt_id => $id});
                };
                if ($@){
                    $self->log->error("remove shirt $id: $@");
                    die mkerror(4993,"Failed to remove shirt $id");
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
    $self->log->debug(dumper $args);
    return $self->db->select('shirt','COUNT(*) AS count',{
        shirt_evnt => $evntId
    })->hash->{count};
}

sub getTableData ($self,$args,$options) {
    my $SORT = '';
    my $db = $self->db;
    my $dbh = $db->dbh;
    $args->{sortColumn} //= 'shirt_id';
    my $evntId = 
        $args->{formData}{evnt_id}
        // $args->{parentFormData}{selection}{evnt_id};
    if ( $args->{sortColumn} ){
        $SORT = 'ORDER BY '.$dbh->quote_identifier($args->{sortColumn}).(
            $args->{sortDesc} 
            ? ' DESC' 
            : ' ASC' 
        );
    }
    my $data = $db->query(<<"SQL_END",$evntId,
    SELECT * FROM (
        SELECT 
            *
        FROM
            shirt 
        WHERE
            shirt_evnt = ?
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
