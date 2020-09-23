package O2hSrv::GuiPlugin::Part;
use Mojo::Base 'CallBackery::GuiPlugin::AbstractTable', -signatures;
use CallBackery::Translate qw(trm);
use CallBackery::Exception qw(mkerror);
use Mojo::JSON qw(true false);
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
            label => trm('Name'),
            type => 'string',
            width => '6*',
            key => 'the_name',
            sortable => true,
        },
        {
            label => trm('Sex'),
            type => 'string',
            width => '6*',
            key => 'sex_name',
            sortable => true,
        },
        {
            label => trm('Year of Birth'),
            type => 'string',
            width => '6*',
            key => 'part_yearofbirth',
            sortable => true,
        },
        # {
        #     label => trm('eMail'),
        #     type => 'string',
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
            width => '6*',
            key => 'tracktok_tag',
            sortable => false,
        },
        {
            label => trm('TT Distance'),
            type => 'string',
            width => '6*',
            key => 'track_distance',
            sortable => false,
        },
        {
            label => trm('SD Distance'),
            type => 'string',
            width => '6*',
            key => 'part_distance_km',
            sortable => false,
        },
        {
            label => trm('Group'),
            type => 'string',
            width => '6*',
            key => 'grop_name',
            sortable => false,
        },
        {
            label => trm('Relay'),
            type => 'string',
            width => '6*',
            key => 'part_relay',
            sortable => false,
        },
        # {
        #     label => trm('Distance in km'),
        #     type => 'string',
        #     width => '6*',
        #     key => 'part_distance_km',
        #     sortable => false,
        # },
        # {
        #     label => trm('Distance Source'),
        #     type => 'string',
        #     width => '6*',
        #     key => 'daso_key',
        #     sortable => false,
        # },
        $shirt ? (
        {
            label => trm('Shirt'),
            type => 'string',
            width => '6*',
            key => 'shirt_name',
            sortable => false,
        },
        {
            label => trm('Shirt Address'),
            type => 'string',
            width => '6*',
            key => 'part_shirt_address',
            sortable => true,
        },
        ) : (),
        {
            label => trm('Pubish'),
            type => 'string',
            width => '6*',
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
    return [] if $self->user
        and not ( $self->user->partId or $self->user->may('admin'));

    return [
        {
            label => trm('New Participant'),
            action => 'popup',
            addToContextMenu => false,
            name => 'AddPartForm',
            key => 'add',
            popupTitle => trm('New Participant'),
            set => {
                height => 650,
                width => 550
            },
            backend => {
                plugin => 'PartForm',
                config => {
                    type => 'add',
                    mode => 'enroller'
                }
            }
        },
        {
            label => trm('Edit Participant'),
            action => 'popup',
            key => 'edit',
            addToContextMenu => true,
            name => 'EditPartForm',
            popupTitle => trm('Edit Participant'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 800,
                width => 550
            },
            backend => {
                plugin => 'PartForm',
                config => {
                    type => 'edit',
                    mode => 'enroller',
                }
            }
        },
        {
            label => trm('Delete Participant'),
            action => 'submitVerify',
            addToContextMenu => true,
            question => trm('Do you really want to delete the selected Participant. This will only work if there are no other entries refering to that participant. Maybe edit the Cancellation Date instead.'),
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
                $self->db->delete('part',{
                    part_id => $id,
                    $adm ? () : (
                        part_enroller => $partId
                    ),
                    part_evnt => $evntId,
                    part_invo => undef                    
                });
                die mkerror(9834,trm("Failed to remove participant"))
                   unless $self->db->query('SELECT changes() AS c')
                    ->hash->{c} == 1;

                return {
                    action => 'reload',
                };
            }
        },
        {
            label => trm('Edit Sponsorlist'),
            action => 'popup',
            key => 'sponsor',
            addToContextMenu => true,
            name => 'EditSponsorList',
            popupTitle => trm('Edit Sponsorlist'),
            buttonSet => {
                enabled => false
            },
            set => {
                height => 650,
                width => 900
            },
            backend => {
                plugin => 'Sponsor',
                config => {
                    mode => 'enroller'
                }
            }
        },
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
            "p.part_id" => { '!=' => $self->user->partId },
            -or => [
                $adm ? () : ("p.part_enroller" => $partId),
                $myGrop ? ("p.part_grop" => $myGrop) : (),
            ]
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

sub getTableRowCount ($self,$args,$options){
    return $self->db->select(\'part as p',[\'COUNT(*) AS count'],$self->WHERE($args))->hash->{count};
}

sub getTableData ($self,$args,$options){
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
        p.part_enroller,
        p.part_email_validated_ts,
        p.part_yearofbirth,
        tracktok_tag,
        grop_name,
        p.part_relay,
        shirt_name,
        p.part_shirt_address,
        p.part_publish,
        p.part_invo,
        p.part_mailinglist,
        daso_key,
        p.part_distance_km,
        track_distance,
        p.part_create_ts,
        p.part_cancellation_ts
    FROM part AS p
    JOIN sex ON p.part_sex = sex_id
    LEFT JOIN tracktok ON p.part_tracktok = tracktok_id
    LEFT JOIN (SELECT DISTINCT a.track_tracktok, 
        a.track_distance_m / 1000.0 AS track_distance
       FROM track AS a
       LEFT JOIN track AS b
            ON a.track_tracktok = b.track_tracktok
            AND a.track_distance_m + a.track_duration_s / 10000.0 < 1.0*b.track_distance_m + b.track_duration_s / 10000.0
       WHERE b.track_tracktok IS NULL
    ) AS t ON p.part_tracktok = t.track_tracktok
    LEFT JOIN grop ON p.part_grop = grop_id
    LEFT JOIN daso ON p.part_distance_daso = daso_id
    LEFT JOIN shirt ON p.part_shirt = shirt_id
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
        my $ok = ( $adm or $row->{part_enroller} == $partId ) 
            ? true : false;
        $row->{_actionSet} = {
            edit => {
                enabled => $ok
            },
            delete => {
                enabled => ($ok and not $row->{part_invo}) ? true : false,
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
