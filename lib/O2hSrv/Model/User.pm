package O2hSrv::Model::User;

use Mojo::Base 'CallBackery::User',-signatures;

use Crypt::ScryptKDF qw(scrypt_hash_verify);;

use CallBackery::Exception qw(mkerror);

has evntId => sub ($self) {
    $self->app->config->cfgHash->{BACKEND}{evnt_id}
};

has partId => sub ($self) {
    my $uid = $self->userId or return;
    my ($partId) = ($uid =~ m/^p:(\d+)$/);
    $self->log->debug("PartId: ".($partId//'NONE'));
    return $partId // 0;
};

sub login ($self,$login,$password) {
    if ($self->SUPER::login($login,$password)){
        return 1;
    }
    if (my $evntId = $self->evntId){
        my $db = $self->mojoSqlDb;
        if (my $part = $db->select('part',undef,{
            part_email => lc($login),
            part_evnt => $evntId,
            part_email_validated_ts => { -not => undef }
        })->hash){
            if (scrypt_hash_verify($password, $part->{part_hash})){
                 $self->userId('p:'.$part->{part_id});
                 return 1;
            }
        }
    }
}

has userId => sub ($self) {
    my $uid = $self->cookieConf->{u};
    $self->log->debug('user id from cookie: '.($uid // 'NONE'));
    return $uid if $uid;
    my $db = $self->mojoSqlDb;
    my $userCount = $db->select('cbuser','COUNT(*) AS count')->hash->{count};
    return ($userCount == 0 ? '__ROOT' : undef );
};

sub mayIEditPart ($self,$partId) {
    if ($self->may('admin')){
        $self->log->debug('admin may edit any part');
        return 1;
    }
    if (not $self->partId or not $partId) {
        $self->log->debug('no partId edit denied');
        return;
    };
    if ($partId == $self->partId) {
        $self->log->debug('partId eq userId edit allowed');
        return 1;
    };
    if ($self->mojoSqlDb->select('part','count(*) as count',{
        -and => [
            part_id => $partId,
            -or => [
                part_enroller => $self->partId,
                part_grop => $self->myGrop
            ]
        ]})->hash->{count} == 1) {
        $self->log->debug('partId is in my group edit allowed');
        return 1;
    }
    return;
}

has myGrop => sub ($self) {
    return ($self->mojoSqlDb->select('grop','grop_id',{
        grop_evnt => $self->app->evntId,
        grop_boss => $self->partId,
    })->hash // {})->{grop_id} // 0;
};

has userInfo => sub ($self) {
    if ($self->partId and $self->evntId){
        my $db = $self->mojoSqlDb;
        if (my $part = $self->mojoSqlDb->select('part',undef,{
            part_id => $self->partId,
            part_evnt => $self->evntId,
            part_email_validated_ts => { -not => undef },
            part_email => { -not => undef }
        })->hash){
            return {
                cbuser_id => 'p:'.$self->partId,
                cbuser_login => $part->{part_email},
            }
        }
        return {};
    }
    return $self->SUPER::userInfo;
};

1;
