package O2hSrv::GuiPlugin::TransportForm;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractForm', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;

=head1 NAME

O2hSrv::GuiPlugin::TransportForm - Room Edit Form

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::TransportForm;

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



has formCfg => sub {
    my $self = shift;
    my $db = $self->db;

    return [
        $self->config->{type} eq 'edit' ? {
            key => 'transport_id',
            label => trm('Id'),
            widget => 'hiddenText',
        } : (),
        {
            key => 'transport_evnt',
            label => trm('Evnt'),
            widget => 'hiddenText',
        },
        {
            key => 'transport_name',
            label => trm('Title'),
            widget => 'text',
            set => {
                required => true,
            }
        },
        {
            key => 'transport_desc',
            label => trm('Description'),
            widget => 'text',
            set => {
                required => true,
            }
        },
        {
            key => 'transport_order',
            label => trm('Order'),
            widget => 'text',
        },

        {
            key => 'transport_scard',
            label => trm('Stempelkarte'),
            widget => 'checkBox',
        },

    ];
};

has actionCfg => sub {
    my $self = shift;
    my $type = $self->config->{type} // 'add';

    my $handler = sub {
        my $self = shift;
        my $args = shift;
        my %metaInfo;
        my $fieldMap = { map {
            "transport_".$_ => $args->{"transport_".$_}
            } qw(name evnt scard desc order)
        };
        if ($type eq 'add') {
            $metaInfo{recId} = $self->db->insert('transport',$fieldMap)->last_insert_id;
        }
        else {
            $self->db->update('transport', $fieldMap,{
                transport_id => $args->{transport_id}}
            );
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
               : trm('Add Transport'),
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
            }
        },
    );
};

sub getAllFieldValues {
    my $self = shift;
    my $args = shift;
    return {
        transport_evnt => $args->{evnt_id}
    } if $self->config->{type} ne 'edit';

    my $id = $args->{selection}{transport_id};
    return {} unless $id;

    my $db = $self->db;
    my $data = $db->select('transport','*',
        ,{transport_id => $id})->hash;
    return $data;
}


1;
__END__

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-02-21 oetiker 0.0 first version

=cut
