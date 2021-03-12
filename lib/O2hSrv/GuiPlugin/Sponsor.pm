package O2hSrv::GuiPlugin::Sponsor;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
=head1 NAME

O2hSrv::GuiPlugin::Sponsor - Sponsor Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Sponsor;

=head1 DESCRIPTION

The Table Gui.

=cut

has checkAccess => sub ($self) {
    return 0 if $self->user->userId eq '__ROOT';
    return 1 if $self->user->partId or $self->user->may('admin');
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
        {
                widget => 'header',
                label => trm('Confirmed'),
                key => 'sum_label'
        },

        {
            key => 'sum_fix',
            widget => 'text',
            set => {
                readOnly => true,
            },
        },
        {
            key => 'sum_pkm',
            widget => 'text',
            set => {
                readOnly => true,
            },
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
            key => 'spon_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '4*',
            key => 'spon_name',
            sortable => true,
        },
        {
            label => trm('eMail'),
            type => 'string',
            width => '3*',
            key => 'spon_email',
            sortable => true,
        },
        {
            label => trm('Lng'),
            type => 'string',
            width => '1*',
            key => 'spon_lang',
            sortable => true,
        },
        {
            label => trm('CHF fix'),
            type => 'number',
            width => '2*',
            key => 'spon_fix',
            sortable => true,
        },
        {
            label => trm('CHF/km'),
            type => 'number',
            width => '2*',
            key => 'spon_pkm',
            sortable => true,
        },

        {
            label => trm('Postal Address'),
            type => 'string',
            width => '1*',
            key => 'spon_postaladress',
            sortable => true,
        },
        {
            label => trm('Created'),
            type => 'text',
            width => '4*',
            key => 'spon_created_ts',
            sortable => true,
        },
        # {
        #     label => trm('Emailed'),
        #     type => 'text',
        #     width => '4*',
        #     key => 'spon_emailed_ts',
        #     sortable => true,
        # },
        {
            label => trm('Confirmed'),
            type => 'text',
            width => '4*',
            key => 'spon_confirmed_ts',
            sortable => true,
        },
        {
            label => trm('Refused'),
            type => 'text',
            width => '4*',
            key => 'spon_refused_ts',
            sortable => true,
        },
        {
            label => trm('IvId'),
            type => 'text',
            width => '2*',
            key => 'spon_invo',
            sortable => true,
        },
        {
            label => trm('Amount'),
            type => 'number',
            width => '2*',
            key => 'spon_sum',
            sortable => true,
        },
        {
            label => trm('Invoiced'),
            type => 'text',
            width => '4*',
            key => 'spon_invoice_ts',
            sortable => true,
        },
        {
            label => trm('Paid'),
            type => 'text',
            width => '4*',
            key => 'spon_payment_ts',
            sortable => true,
        },
     ]
};


=head2 actionCfg

Only users who can write get any actions presented.

=cut

has actionCfg => sub {
    my $self = shift;
    my $mode = $self->config->{mode};
    return [
        {
            label => trm('Add'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddSponsorForm'.$mode,
            key => 'add',
            popupTitle => trm('New Sponsor'),
            set => {
                height => 620,
                width => 550
            },
            backend => {
                plugin => 'SponsorForm',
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
            name => 'EditSponsorForm'.$mode,
            popupTitle => trm('Edit Sponsor'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 620,
                width => 550
            },
            backend => {
                plugin => 'SponsorForm',
                config => {
                    type => 'edit',
                }
            }
        },
        {
            label => trm('Remove Sponsor'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Sponsor?'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $id = $args->{selection}{spon_id};
                die mkerror(4992,"You have to select a sponsor member first")
                    if not $id;

                my $partId = $args->{part_id};
                $self->log->debug(dumper $args);
                die mkerror(2883,trm('access denied'))
                    unless $self->user->may('admin')
                    or $self->user->mayIEditPart($partId);

                my @OR = ();
                if (not $self->user->may('admin') ) {
                    @OR = ( spon_part => $partId );
                }
                $self->db->delete('spon',{
                    spon_id => $id,
                    spon_refused_ts => undef,
                    spon_invo => undef
                    @OR
                });

                die mkerror(7542,trm("Failed delete sponsor"))
                    unless $self->db->query('SELECT changes() AS c')
                        ->hash->{c} == 1;

                return {
                    action => 'reload',
                };
            }
        },
        $self->makeExportAction()
    ];
};

sub db {
    shift->user->mojoSqlDb;
};

sub getAllFieldValues ($self,$args,$current,$options) {
    my $partId = $self->config->{mode} eq 'part'
        ? $args->{part_id}
        : $args->{selection}{part_id};
    die mkerror(8813,trm('access denied'))
        unless $partId and $self->user->mayIEditPart($partId);
    my $sum = $self->db->select('spon',
        [\'SUM(spon_fix) AS sum_fix',\'SUM(spon_pkm) AS sum_pkm'], {
            spon_part => $partId,
            spon_confirmed_ts => { '!=' => undef },
            spon_refused_ts => undef,
        })->hash;
    return {
        sum_pkm => sprintf("%.2f CHF/km",$sum->{sum_pkm}//0),
        sum_fix => sprintf("%.2f CHF",$sum->{sum_fix}//0),
        part_id => $partId,
    };
}

sub getTableRowCount ($self,$args,$options={}) {
    #$self->log->debug(dumper $args);
    my $partId =
        $self->config->{mode} eq 'part'
        ? $args->{parentFormData}{part_id} // $args->{part_id}
        : $args->{parentFormData}{selection}{part_id} // $args->{part_id};
    die mkerror(8888,trm('access denied'))
        unless $partId and $self->user->mayIEditPart($partId);

    return $self->db->select('spon','COUNT(*) AS count', {
        spon_part => $partId,
    })->hash->{count};
}

sub getTableData ($self,$args,$options={}) {
    my $SORT = '';
    my $db = $self->db;
    my $dbh = $db->dbh;
    #$self->log->debug('getTableData'.dumper $args);
    my $partId =
        $self->config->{mode} eq 'part'
        ? $args->{parentFormData}{part_id} // $args->{formData}{part_id}
        : $args->{parentFormData}{selection}{part_id} // $args->{formData}{part_id};
    die mkerror(2883,trm('access denied'))
        unless $partId and $self->user->mayIEditPart($partId);

    if ( $args->{sortColumn} ){
        $SORT = 'ORDER BY '.$dbh->quote_identifier($args->{sortColumn}).(
            $args->{sortDesc}
            ? ' DESC'
            : ' ASC'
        );
    }
    my $data = $db->query(<<"SQL_END",$partId,
    SELECT * FROM (
        SELECT
            spon.*,
            COALESCE(spon_fix,0) + COALESCE(1.0 * spon_pkm * partdistview_distance_km,0) AS spon_sum,
            invo.invo_create_ts AS spon_invoice_ts,
            camt54_booking_ts AS spon_payment_ts
        FROM
            spon
        JOIN partdistview ON spon_part = part_id
        LEFT JOIN invo ON invo_id = spon_invo
        LEFT JOIN (SELECT camt54_invo, max(camt54_booking_ts) AS camt54_booking_ts from camt54 group by camt54_invo)
            ON camt54_invo = spon_invo
        WHERE
            spon_part = ?
    )
    $SORT
    LIMIT ? OFFSET ?
SQL_END
       $args->{lastRow}-$args->{firstRow}+1,
       $args->{firstRow},
    )->hashes;
    for my $row (@$data) {
        for my $f (qw(created emailed confirmed refused invoice payment)){
            my $field = "spon_${f}_ts";
            $row->{$field}
                = localtime($row->{$field})->strftime('%d.%m.%Y %H:%M')
                    if $row->{$field};
        }
        $row->{_actionSet} = {
            edit => {
                enabled => $row->{spon_refused_ts} || $row->{spon_invo} ? false : true
            },
            delete => {
                enabled => $row->{spon_refused_ts}  || $row->{spon_invo}? false : true,
            },
        };

    }
    return $data;
}

has grammar => sub ($self) {
    $self->mergeGrammar(
        $self->SUPER::grammar,
        {
            _vars => [ qw(mode) ],
            type => {
                _doc => 'part or enroller',
                _re => '(part|enroller)',
                _default => 'enroller'
            }
        },
    );
};
1;

__END__

=head1 COPYRIGHT

Copyright (c) 2020 by Tobias Oetiker. All rights reserved.

=head1 AUTHOR

S<Tobias Oetiker E<lt>tobi@oetiker.chE<gt>>

=head1 HISTORY

 2020-07-20 oetiker 0.0 first version

=cut
