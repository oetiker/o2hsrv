package O2hSrv::GuiPlugin::Part;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
use Mojo::Util qw(dumper);
use Time::Piece;
use Text::ParseWords;

=head1 NAME

O2hSrv::GuiPlugin::Part - Part Table

=head1 SYNOPSIS

 use O2hSrv::GuiPlugin::Part;

=head1 DESCRIPTION

The Table Gui.

=cut

has checkAccess => sub {
    my $self = shift;
    return 0 if $self->user->userId eq '__ROOT';
    return 1;
};


=head1 METHODS

All the methods of L<CallBackery::GuiPlugin::AbstractTable> plus:

=cut

has formCfg => sub {
    my $self = shift;
    return [
        {
            key => 'search',
            widget => 'text',
            set => {
                allowGrowX => true,
                allowShrinkX => true,
                maxWidth => 300,
                minWidth => 20,
                placeholder => trm('search words ...'),
            },
        },
    ];
};

=head2 tableCfg


=cut

sub _translations {
    trm('male');
    trm('female');
}

has tableCfg => sub {
    my $self = shift;
    my $shirt = $self->db->select('shirt','COUNT(*) AS c',{
        shirt_evnt => $self->app->evntId
    })->hash->{c};
    return [
        {
            label => trm('Id'),
            type => 'number',
            width => '2*',
            key => 'part_id',
            sortable => true,
            primary => true
        },
        {
            label => trm('SNR'),
            type => 'number',
            width => '1*',
            key => 'part_snr',
            sortable => true,
        },
        {
            label => trm('Name'),
            type => 'string',
            width => '4*',
            key => 'the_name',
            sortable => true,
        },
        {
            label => trm('Sex'),
            type => 'string',
            width => '1*',
            key => 'sex_name',
            sortable => true,
        },
        {
            label => trm('Year of Birth'),
            type => 'string',
            width => '1*',
            key => 'part_yearofbirth',
            sortable => true,
        },
        {
            label => trm('Transport'),
            type => 'string',
            width => '3*',
            key => 'transport_name',
            sortable => true,
        },
        
        #{
        #    label => trm('eMail'),
        #    type => 'string',
        #     width => '6*',
        #     key => 'part_email',
        #     sortable => true,
        # },
        # {
        #     label => trm('eMail ok'),
        #     type => 'string',
        #     width => '6*',
        #     key => 'part_email_validated_ts',
        #     sortable => true,
        # },
        {
            label => trm('TrackTok'),
            type => 'string',
            width => '2*',
            key => 'tracktok_tag',
            sortable => false,
        },
        {
            label => trm('TT Distance'),
            type => 'string',
            width => '2*',
            key => 'trackview_distance_km',
            sortable => false,
        },
        {
            label => trm('SD Distance'),
            type => 'string',
            width => '2*',
            key => 'part_distance_km',
            sortable => true,
        },
        {
            label => trm('Lap Count'),
            type => 'string',
            width => '2*',
            key => 'part_lapcount',
            sortable => true,
        },
        {
            label => trm('CHF'),
            type => 'string',
            width => '1*',
            key => 'spon_fix',
        },
        {
            label => trm('CHF/km'),
            type => 'string',
            width => '1*',
            key => 'spon_pkm',
        },
        {
            label => trm('CHF Expected'),
            type => 'string',
            width => '1*',
            key => 'partview_spon_chf',
        },
        {
            label => trm('SponsorLink'),
            type => 'string',
            width => '1*',
            key => 'spon_link',
        },
        {
            label => trm('Group'),
            type => 'string',
            width => '2*',
            key => 'grop_name',
            sortable => true,
        },
        # {
        #     label => trm('Relay'),
        #     type => 'string',
        #     width => '6*',
        #     key => 'part_relay',
        #     sortable => false,
        # },
        $shirt ? (
        {
            label => trm('Shirt'),
            type => 'string',
            width => '3*',
            key => 'shirt_name',
            sortable => false,
        },
        {
            label => trm('Shirt Price'),
            type => 'string',
            width => '1*',
            key => 'shirt_price',
            sortable => false,
        },
        {
            label => trm('Fee Invoiced'),
            type => 'string',
            width => '1*',
            key => 'fee_invo',
            sortable => false,
        },
        {
            label => trm('Fee Paid'),
            type => 'string',
            width => '1*',
            key => 'fee_paid',
            sortable => false,
        },

        #{
        #    label => trm('Shirt Address'),
        #    type => 'string',
        #    width => '1*',
        #    key => 'part_shirt_address',
        #    sortable => false,
        #},
        ) : (),
        {
            label => trm('Enroller'),
            type => 'string',
            width => '1*',
            key => 'enroller_email',
            sortable => true,
        },
        {
            label => trm('LapCount'),
            type => 'string',
            width => '1*',
            key => 'part_lapcount',
            sortable => true,
        },
        {
            label => trm('Pubish'),
            type => 'string',
            width => '1*',
            key => 'part_publish',
            sortable => true,
        },
        # {
        #     label => trm('Cancellation'),
        #     type => 'string',
        #     width => '6*',
        #     key => 'part_cancellation_ts',
        #     sortable => true,
        # },
     ]
};

=head2 actionCfg

Only users who can write get any actions presented.

=cut

has actionCfg => sub ($self) {
    # While the config is loaded, the plugin is prototyped with a MockUser
    # which answers every access question with 'yes'. That pass has to see
    # ALL popup actions, or their backend plugins never get registered and
    # the frontend fails with 'No prototype for Parts_<key>'.
    my $isProto = ($self->{prototype} or ref $self->user eq 'MockUser') ? 1 : 0;

    return [] if not $isProto and $self->user
        and not ( ( $self->user->can('partId') and $self->user->partId ) or $self->user->may('admin'));

    # admins enroll participants through the admin tools, so they do not get
    # the 'New Participant' button here
    my $isAdm = (not $isProto and $self->user and $self->user->may('admin'));

    return [
        $isAdm ? () : {
            label => trm('New Participant'),
            action => 'popup',
            addToContextMenu => false,
            key => 'add',
            popupTitle => trm('New Participant'),
            set => {
                height => 850,
                width => 550
            },
            backend => {
                plugin => 'PartForm',
                config => {
                    type => 'add',
                }
            }
        },
        {
            label => trm('Edit Participant'),
            action => 'popup',
            key => 'edit',
            addToContextMenu => true,
            popupTitle => trm('Edit Participant'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 850,
                width => 550
            },
            backend => {
                plugin => 'PartForm',
                config => {
                    type => 'edit',
                }
            }
        },
        {
            label => trm('Delete Participant'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Participant?'),
            key => 'delete',
            buttonSet => {
                enabled => false
            },
            actionHandler => sub {
                my $self = shift;
                my $args = shift;
                my $evntId = $self->app->evntId;
                my $adm = $self->user->may('admin');
                my $partId = $self->user->partId;
                my $id = $args->{selection}{part_id};
                die mkerror(4992,"You have to select a participant first")
                    if not $id;
                $self->db->update('part',{
                        part_cancellation_ts => time,
                        part_email => \["part_email || ?","-".time ]
                    },
                    {
                        part_id => $id,
                        $adm ? () : (
                            part_enroller => $partId
                        ),
                        part_evnt => $evntId,
                });
                die mkerror(9834,trm("Failed to remove participant"))
                   unless $self->db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;

                return {
                    action => 'reload',
                };
            },
        },
        {
            label => trm('Edit Sponsorlist'),
            action => 'popup',
            key => 'sponsor',
            addToContextMenu => true,
            popupTitle => trm('Edit Sponsorlist'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 650,
                width => 1200
            },
            backend => {
                plugin => 'Sponsor',
                config => {
                    mode => 'enroller'
                }
            }
        },
        $self->makeExportAction(
            extraCols => [
                {   type    => 'qrCode',
                    content => 'spon_link',
                    label   => trm('SponsorLink QR'),
                },
            ],
        )
    ];
};

sub db {
    shift->user->mojoSqlDb;
};

my $keyMap = {
    given => 'p.part_given',
    family => 'p.part_family',
    email => 'p.part_email',
};

sub WHERE {
    my $self = shift;
    my $args = shift;
    my $evnt_id = $self->app->evntId;
    my $adm = $self->user->may('admin');
    my $partId = $self->user->partId;
    my $myGrop = $self->user->myGrop;
    my $where = {
        -and => [
            "p.part_evnt" => $evnt_id,
            $adm ? () : (-or => [
                "p.part_id" => $partId,
                "p.part_enroller" => $partId,
                $myGrop ? ("p.part_grop" => $myGrop) : (),
            ]),
            'p.part_cancellation_ts' => undef
        ]
    };

    if (my $str = $args->{formData}{search}) {
        chomp($str);
        for my $search (quotewords('\s+', 0, $str)){
            chomp($search);
            my $match = join('|',keys %$keyMap);
            if ($search =~ m/^($match):(.+)/){
                my $key = $keyMap->{$1};
                push @{$where->{-and}},
                    ref $key eq 'CODE' ?
                    $key->($2) : ($key => $2)
            }
            else {
                my $lsearch = "%${search}%";
                push @{$where->{-and}}, (
                    -or => [
                        map {
                            $keyMap->{$_} => { -like => $lsearch }
                        } keys %$keyMap
                    ]
                )
            }
        }
    }
    return $where;
}

sub getTableRowCount ($self,$args,$options={}) {
    return $self->db->select(\'part as p',[\'COUNT(*) AS count'],$self->WHERE($args))->hash->{count};
}

sub getTableData ($self,$args,$options={}){
    $self->log->debug(dumper [$args,$options]);
    my $SORT = '';
    my $db = $self->db;
    my $dbh = $db->dbh;
    my $sql = SQL::Abstract->new;
    if ( $args->{sortColumn} ){
        my $prefix = $args->{sortColumn} =~ /^part/ ? 'p.':'';
        $SORT = $prefix.$dbh->quote_identifier($args->{sortColumn}).(
            $args->{sortDesc}
            ? ' DESC'
            : ' ASC'
        );
    }
    my $WHERE = $self->WHERE($args);
    my ($where,@where_bind) = $sql->where($WHERE,$SORT);
    $self->log->debug($where);
    my $data = $db->query(<<"SQL_END",
    SELECT
        p.part_id,
        p.part_given || ' ' || p.part_family AS the_name,
        sex_name,
        p.part_email,
        p.part_snr,
        p.part_enroller,
        p.part_lapcount,
        e.part_email AS enroller_email,
        p.part_email_validated_ts,
        p.part_yearofbirth,
        p.spon_fix,
        p.spon_pkm,
        p.partview_spon_chf,
        tracktok_tag,
        grop_name,
        grop_boss,
        p.part_relay,
        shirt_name,
        shirt_price,
        p.fee_invo,
        p.fee_paid,
        transport_name,
        trackview_distance_km,
        p.part_shirt_address,
        p.part_publish,
        p.part_invo,
        p.part_id,
        p.part_mailinglist,
        p.part_distance_km,
        trackview_distance_km,
        p.part_create_ts,
        p.part_cancellation_ts
    FROM partview AS p
    LEFT JOIN trackview ON trackview.track_tracktok = p.part_tracktok AND trackview.track_evnt = p.part_evnt
    LEFT JOIN tracktok ON p.part_tracktok = tracktok_id
    LEFT JOIN part AS e ON p.part_enroller = e.part_id
    $where
    LIMIT ? OFFSET ?
SQL_END
       @where_bind,
       $args->{lastRow}-$args->{firstRow}+1,
       $args->{firstRow},
    )->hashes;
    my $adm = $self->user->may('admin');
    my $partId = $self->user->partId;
    for my $row (@$data) {
        my $ok = ( $adm 
            or ($row->{part_enroller} and $row->{part_enroller} == $partId )
            or $row->{part_id} == $partId
            or ($row->{grop_boss} and $row->{grop_boss} == $partId )
        )
            ? true : false;
        $row->{spon_link} = $self->app->config->cfgHash->{BACKEND}{base_url}
        . '/' . $row->{part_id};
        if ($partId == $row->{part_id}){
            $row->{the_name} = "$row->{the_name} (ICH)";
        }
        $row->{_actionSet} = {
            edit => {
                enabled => $ok
            },
            delete => {
                enabled => ($ok and $row->{part_id} != $partId) ? true : false,
            },
            sponsor => {
                enabled => $ok,
            }
        };
        for my ${key} (qw(cancellation create email_validated)) {
            my $f = "part_${key}_ts";
            next if not $row->{$f};
            $row->{$f} = localtime($row->{$f})->strftime("%d.%m.%Y")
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

 insert into spon (spon_part,spon_email,spon_name,spon_pkm,spon_created_ts,spon_confirmed_ts) select part_id,'donor@example.org','Donor Name',5,1631965888,1631965888 FROM part WHERE part_grop = 43 AND part_evnt = 7;


 "donor name" <donor@example.org>; 